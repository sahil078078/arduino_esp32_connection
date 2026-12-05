"""Build Arduino firmware in the app-managed compiler environment."""

import base64
import hashlib
import io
import json
import os
import platform
import re
import shutil
import stat
import subprocess
import sys
import tarfile
import tempfile
import urllib.error
import urllib.request
import zipfile
from pathlib import Path, PurePosixPath


STATE = Path.home() / ".arduino-workbench"
CLI = STATE / "arduino-cli"
ARDUINO_DATA = STATE / "packages-data"
CLI_VERSION = "1.6.0"
CATALOG = json.loads(Path(__file__).with_name("boards.json").read_text(encoding="utf-8"))
CORE_VERSIONS = CATALOG["cores"]
ESP_INDEX = "https://espressif.github.io/arduino-esp32/package_esp32_index.json"
CLI_RELEASES = {
    "aarch64": ("ARM64", "2ed4e1436bb3be1265966af8eba95dd25e28f3a9f92d0a58d371ed14dbaf550f"),
    "x86_64": ("64bit", "321ee249f44c78053234fec0f36101092bc6021bf24939e15e0cc2449c5ed250"),
}
BOARDS = {board["fqbn"]: board for board in CATALOG["boards"]}
NAME = re.compile(r"[A-Za-z0-9_][A-Za-z0-9_-]{0,62}\Z")
FILE = re.compile(r"[A-Za-z0-9_][A-Za-z0-9_.-]{0,62}\.(ino|h|hpp|c|cpp|S)\Z")
MAX_REQUEST = 36 * 1024 * 1024
MAX_ARCHIVE = 16 * 1024 * 1024
MAX_ARCHIVES = 24 * 1024 * 1024
MAX_EXTRACTED = 128 * 1024 * 1024
MAX_LOG = 48000


class BuildError(Exception):
    def __init__(self, message, log=""):
        super().__init__(message)
        self.log = log[-MAX_LOG:]


def fetch_cli():
    if os.access(CLI, os.X_OK):
        return
    release = CLI_RELEASES.get(platform.machine())
    if release is None:
        raise BuildError("The on-device compiler requires 64-bit ARM or x86-64 Android.")
    arch, expected = release
    archive_name = f"arduino-cli_{CLI_VERSION}_Linux_{arch}.tar.gz"
    url = f"https://github.com/arduino/arduino-cli/releases/download/v{CLI_VERSION}/{archive_name}"
    with tempfile.TemporaryDirectory(dir=STATE) as directory:
        destination = Path(directory)
        with urllib.request.urlopen(url, timeout=45) as response:
            archive = response.read(24 * 1024 * 1024 + 1)
        if not archive or hashlib.sha256(archive).hexdigest() != expected:
            raise BuildError("The Arduino CLI download did not match its published SHA-256 checksum.")
        executable = destination / "arduino-cli"
        with tarfile.open(fileobj=io.BytesIO(archive), mode="r:gz") as tar:
            entry = tar.getmember("arduino-cli")
            if not entry.isfile() or entry.size > 96 * 1024 * 1024:
                raise BuildError("The Arduino CLI download is missing its executable.")
            with tar.extractfile(entry) as src, executable.open("wb") as dest:
                shutil.copyfileobj(src, dest)
        executable.chmod(0o700)
        executable.replace(CLI)


def core_directory(core):
    vendor, architecture = core.split(":")
    return ARDUINO_DATA / "packages" / vendor / "hardware" / architecture / CORE_VERSIONS[core]


def installed(core):
    return os.access(CLI, os.X_OK) and (core_directory(core) / "platform.txt").is_file()


def run_cli(core, arguments, *, seconds, message):
    config = STATE / ("esp32.json" if core.startswith("esp32:") else "avr.json")
    directories = {
        "data": str(ARDUINO_DATA),
        "downloads": str(STATE / "downloads"),
        "user": str(STATE / "sketchbook"),
    }
    config.write_text(json.dumps({
        "board_manager": {"additional_urls": [ESP_INDEX] if core.startswith("esp32:") else []},
        "directories": directories,
        "metrics": {"enabled": False},
        "updater": {"enable_notification": False},
    }), encoding="utf-8")
    with tempfile.TemporaryFile() as output:
        try:
            process = subprocess.run(
                [str(CLI), "--config-file", str(config), *arguments],
                cwd=STATE, stdout=output, stderr=subprocess.STDOUT,
                timeout=seconds, check=False,
            )
        except subprocess.TimeoutExpired as error:
            raise BuildError("The Arduino compiler timed out.") from error
        output.seek(0, os.SEEK_END)
        output.seek(max(0, output.tell() - MAX_LOG))
        log = output.read().decode("utf-8", "replace").strip()
        if process.returncode:
            raise BuildError(message, log)
        return log


def prepare(core):
    if installed(core):
        return {"log": f"{core} {CORE_VERSIONS[core]} is ready."}
    fetch_cli()
    run_cli(core, ["core", "update-index"], seconds=180, message="Could not download the board index.")
    core_id = f"{core}@{CORE_VERSIONS[core]}"
    log = run_cli(core, ["core", "install", core_id], seconds=1900, message=f"Could not install {core_id}.")
    if not installed(core):
        raise BuildError("The board toolchain did not finish installing.", log)
    return {"log": log or f"{core_id} is ready."}


def extract_library(archive, path):
    with zipfile.ZipFile(io.BytesIO(archive)) as bundle:
        files = {}
        folded_paths = set()
        size = 0
        entries = bundle.infolist()
        if len(entries) > 15000:
            raise BuildError("The library ZIP contains too many files.")
        for entry in entries:
            parts = PurePosixPath(entry.filename).parts
            mode = stat.S_IFMT(entry.external_attr >> 16)
            if (not parts or parts[0] == "/" or ".." in parts or
                    any(":" in part or "\\" in part or "\x00" in part for part in parts) or
                    mode not in (0, stat.S_IFREG, stat.S_IFDIR)):
                raise BuildError("The library ZIP contains an unsupported file path or link.")
            if entry.is_dir() or parts[0] == "__MACOSX" or parts[-1] == ".DS_Store":
                continue
            folded = tuple(part.casefold() for part in parts)
            if folded in folded_paths:
                raise BuildError("The library ZIP contains duplicate source paths.")
            folded_paths.add(folded)
            files[parts] = entry
            size += entry.file_size
            if size > MAX_EXTRACTED:
                raise BuildError("The unpacked library ZIP is too large.")

        markers = [parts[:-1] for parts in files if parts[-1] == "library.properties"]
        if markers:
            shortest = min(map(len, markers))
            roots = [parts for parts in markers if len(parts) == shortest]
        else:
            # Older Arduino libraries can consist of headers and sources with no properties file.
            headers = [parts[:-1] for parts in files if parts[-1].endswith((".h", ".hpp"))]
            if not headers:
                raise BuildError("Choose an Arduino library ZIP with library.properties or header files.")
            shortest = min(map(len, headers))
            roots = list(set(parts[:-1] if parts[-1:] == ("src",) else parts
                             for parts in headers if len(parts) == shortest))
        if len(roots) != 1:
            raise BuildError("Choose a ZIP containing one Arduino library.")
        root = roots[0]
        folder = root[-1] if root else path.name
        folder = re.sub(r"[^A-Za-z0-9_.-]", "_", folder).strip("._-")[:63] or path.name
        destination = path.parent / folder
        if destination.exists():
            raise BuildError("Two imported ZIPs contain libraries with the same folder name.")
        for parts, entry in files.items():
            if parts[:len(root)] != root:
                continue
            file = destination.joinpath(*parts[len(root):])
            file.parent.mkdir(parents=True, exist_ok=True)
            with bundle.open(entry) as src, file.open("xb") as dest:
                shutil.copyfileobj(src, dest)
        return destination, size


def libraries_for(request, path):
    archives = request.get("libraries", [])
    if not isinstance(archives, list) or len(archives) > 32:
        raise BuildError("Too many ZIP libraries were selected.")
    expanded, total = 0, 0
    for index, item in enumerate(archives):
        if not isinstance(item, dict):
            raise BuildError("An imported library could not be decoded.")
        name = str(item.get("name", "Library"))[:160]
        try:
            archive = base64.b64decode(item["zip"], validate=True)
            total += len(archive)
            if len(archive) > MAX_ARCHIVE or total > MAX_ARCHIVES:
                raise BuildError("The ZIP exceeds the library size limit.")
            folder, size = extract_library(archive, path / f"Library{index}")
            expanded += size
            if expanded > MAX_EXTRACTED:
                raise BuildError("The unpacked libraries are too large.")
        except (BuildError, KeyError, TypeError, ValueError, OSError, RuntimeError, zipfile.BadZipFile) as error:
            raise BuildError(f"{name}: {error}") from error
        yield folder


def verify(core, fqbn, request):
    if not installed(core):
        raise BuildError("Prepare the compiler for this board in Code tools.")
    board = BOARDS[fqbn]
    options = request.get("options", {})
    allowed = {name: menu["choices"] for name, menu in board.get("menus", {}).items()}
    if fqbn == "arduino:avr:nano":
        allowed["cpu"] = ("atmega328", "atmega328old", "atmega168")
    if not isinstance(options, dict) or any(
            key not in allowed or not isinstance(value, str) or value not in allowed[key]
            for key, value in options.items()):
        raise BuildError("The selected board options are invalid.")
    board_spec = fqbn
    if options:
        board_spec += ":" + ",".join(f"{key}={value}" for key, value in options.items())
    name = request.get("name", "")
    files = request.get("files", {})
    if (not isinstance(name, str) or not NAME.fullmatch(name) or
            not isinstance(files, dict) or not 1 <= len(files) <= 40 or f"{name}.ino" not in files or
            any(not FILE.fullmatch(file) or not isinstance(source, str) for file, source in files.items())):
        raise BuildError("Choose a valid sketch with an .ino file matching its name.")
    with tempfile.TemporaryDirectory(prefix="verify-", dir=STATE) as directory:
        workspace = Path(directory)
        sketch, build, output = workspace / "source" / name, workspace / "build", workspace / "output"
        sketch.mkdir(parents=True)
        for file, source in files.items():
            (sketch / file).write_text(source, encoding="utf-8")
        command = ["compile", "--fqbn", board_spec, "--jobs", "2",
                   "--build-path", str(build), "--output-dir", str(output)]
        for library in libraries_for(request, workspace / "libraries"):
            command.extend(("--library", str(library)))
        log = run_cli(core, [*command, str(sketch)], seconds=630, message="Compilation failed.")
        prefix = f"{name}.ino"

        def artifact(suffix):
            for folder in (output, build):
                path = folder / f"{prefix}{suffix}"
                if path.is_file():
                    return path
            raise BuildError(f"The compiler did not produce {prefix}{suffix}.", log)

        upload = board["upload"]
        flash = re.match(r"\d+", options.get("FlashSize", board.get("flash", "")))
        if (upload == "export" or
                (upload == "mega" and options.get("cpu") == "atmega1280") or
                (fqbn == "arduino:avr:nano" and options.get("cpu") == "atmega168") or
                (upload == "esp" and flash and int(flash.group()) > 16)):
            return {"log": log, "archive": export_firmware(output, build, core, prefix)}
        if upload in ("avr", "mega"):
            return {"log": log, "hex": artifact(".hex").read_text(encoding="ascii")}
        segments = {
            board["bootOffset"]: artifact(".bootloader.bin"),
            0x8000: artifact(".partitions.bin"),
            0xE000: core_directory(core) / "tools" / "partitions" / "boot_app0.bin",
            0x10000: artifact(".bin"),
        }
        if any(not file.is_file() or file.stat().st_size > 16 * 1024 * 1024
               for file in segments.values()):
            raise BuildError("The compiler did not produce complete ESP32 firmware.", log)
        return {"log": log, "segments": {
            str(address): base64.b64encode(file.read_bytes()).decode("ascii")
            for address, file in segments.items()
        }}


def export_firmware(output, build, core, prefix):
    files = {}
    extensions = (".hex", ".bin", ".uf2", ".dfu", ".elf", ".ota")
    for folder in (output, build):
        if not folder.is_dir():
            continue
        for file in folder.iterdir():
            if file.is_file() and file.name.startswith(prefix) and file.name.endswith(extensions):
                files.setdefault(file.name, file)
    if not files:
        raise BuildError("The compiler did not return any firmware files.")
    if core == "esp32:esp32":
        boot = core_directory(core) / "tools" / "partitions" / "boot_app0.bin"
        if boot.is_file():
            files[boot.name] = boot
        flash_args = build / "flash_args"
        if flash_args.is_file():
            files[flash_args.name] = flash_args
    archive = io.BytesIO()
    with zipfile.ZipFile(archive, "w", compression=zipfile.ZIP_DEFLATED) as bundle:
        for name, file in files.items():
            bundle.write(file, name)
    if archive.tell() > 16 * 1024 * 1024:
        raise BuildError("The compiled firmware ZIP is too large to export.")
    return base64.b64encode(archive.getvalue()).decode("ascii")


def build(request):
    stage = request["stage"]
    fqbn = request["fqbn"]
    if fqbn not in BOARDS:
        raise BuildError("Select a supported board model.")
    core = fqbn.rsplit(":", 1)[0]
    STATE.mkdir(mode=0o700, parents=True, exist_ok=True)
    if stage == "prepare":
        reply = prepare(core)
        marker = STATE / "ready" / core.replace(":", "-")
        marker.parent.mkdir(exist_ok=True)
        marker.touch()
        return reply
    if stage == "verify":
        return verify(core, fqbn, request)
    raise BuildError("Unknown on-device compiler operation.")


def run(request_path, result_path):
    with Path(request_path).open("rb") as source:
        data = source.read(MAX_REQUEST + 1)
    try:
        if len(data) > MAX_REQUEST:
            raise BuildError("The sketch and libraries exceed the local build size limit.")
        reply = build(json.loads(data))
    except BuildError as error:
        reply = {"error": str(error), "log": error.log}
    except (KeyError, OSError, TypeError, ValueError, urllib.error.URLError) as error:
        reply = {"error": "The on-device toolchain could not complete the operation.", "log": str(error)}
    Path(result_path).write_text(json.dumps(reply), encoding="utf-8")


if __name__ == "__main__":
    run(sys.argv[1], sys.argv[2])
