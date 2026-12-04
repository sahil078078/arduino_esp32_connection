import 'dart:async';
import 'dart:typed_data';

import 'package:arduino_control_app/src/models/arduino_workbench_model.dart';
import 'package:arduino_control_app/src/screens/arduino_workbench_screen.dart';
import 'package:arduino_control_app/src/services/arduino_library_store.dart';
import 'package:arduino_control_app/src/services/arduino_local_compiler.dart';
import 'package:arduino_control_app/src/services/arduino_sketch_store.dart';
import 'package:arduino_control_app/src/services/arduino_usb_service.dart';
import 'package:arduino_control_app/src/theme/app_theme.dart';
import 'package:dropdown_button2/dropdown_button2.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _uno = 'arduino:avr:uno';
const _device = ArduinoUsbDevice(
  id: '42:0',
  name: 'USB UART',
  vendorId: 0x2341,
  productId: 0x0043,
  portIndex: 0,
);

class MemorySketchStore extends ArduinoSketchStore {
  JsonObject? data;
  @override
  Future<JsonObject?> load() async => data;
  @override
  Future<void> save(JsonObject data) async => this.data = data;
}

class FakeLibraryStore extends ArduinoLibraryStore {
  @override
  Future<List<ArduinoInstalledLibrary>> installed() async => const [
    ArduinoInstalledLibrary(
      filename: 'Sensor.zip',
      name: 'Sensor Kit',
      version: '1.2.0',
      headers: ['SensorKit.h'],
    ),
  ];
}

class FakeCompiler extends ArduinoLocalCompiler {
  final verified = <({ArduinoSketch sketch, String board})>[];
  var configured = true;
  var termuxInstalled = true;
  var installRequests = 0;

  @override
  Future<ArduinoCompilerStatus> status({String? fqbn}) async => !termuxInstalled
      ? ArduinoCompilerStatus.termuxMissing
      : configured
      ? ArduinoCompilerStatus.ready
      : ArduinoCompilerStatus.setupRequired;

  @override
  Future<bool> installTermux() async {
    installRequests++;
    return termuxInstalled = true;
  }

  @override
  Future<String> prepare({required String fqbn}) async {
    configured = true;
    return 'Ready';
  }

  @override
  Future<ArduinoLocalBuild> verify(
    ArduinoSketch sketch,
    String fqbn, {
    ArduinoLibraryStore? libraryStore,
    Map<String, String> options = const {},
  }) async {
    if (!configured) {
      throw const ArduinoLocalCompilerException(
        'Set up the compiler in Code tools.',
      );
    }
    verified.add((sketch: sketch, board: fqbn));
    return const ArduinoLocalBuild(
      log: 'Verified sketch',
      intelHex: ':00000001FF',
    );
  }
}

class FakePhoneUsb implements ArduinoUsbService {
  final changed = StreamController<void>.broadcast();
  final connected = StreamController<bool>.broadcast();
  final received = StreamController<String>.broadcast();
  List<ArduinoUsbDevice> ports = [];
  final writes = <String>[];
  final flashed = <({ArduinoUsbDevice device, String fqbn, String? hex})>[];
  ({ArduinoUsbDevice device, int baud})? session;

  @override
  Future<bool> isSupported() async => true;
  @override
  Future<List<ArduinoUsbDevice>> devices() async => ports;
  @override
  Stream<void> get deviceChanges => changed.stream;
  @override
  Stream<bool> get connectionChanges => connected.stream;
  @override
  Stream<String> get incoming => received.stream;
  @override
  Stream<double> get uploadProgress => const Stream.empty();

  @override
  Future<void> connect(ArduinoUsbDevice device, int baud) async {
    session = (device: device, baud: baud);
    connected.add(true);
  }

  @override
  Future<void> write(String text) async => writes.add(text);

  @override
  Future<void> disconnect() async {
    session = null;
    connected.add(false);
  }

  @override
  Future<void> uploadFirmware(
    ArduinoUsbDevice device, {
    required String fqbn,
    String? intelHex,
    Map<int, Uint8List> flashSegments = const {},
  }) async {
    flashed.add((device: device, fqbn: fqbn, hex: intelHex));
  }

  @override
  void dispose() {
    unawaited(changed.close());
    unawaited(connected.close());
    unawaited(received.close());
  }
}

Future<void> _openWorkbench(
  WidgetTester tester,
  MemorySketchStore store,
  FakePhoneUsb usb,
  FakeCompiler compiler, {
  ArduinoLibraryStore? libraryStore,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(360, 760);
  addTearDown(tester.view.reset);
  addTearDown(usb.dispose);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.lightTheme,
      home: ArduinoWorkbenchScreen(
        store: store,
        usbService: usb,
        compiler: compiler,
        libraryStore: libraryStore,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('Code tools downloads Termux through the app setup flow', (
    tester,
  ) async {
    final compiler = FakeCompiler()
      ..termuxInstalled = false
      ..configured = false;
    await _openWorkbench(tester, MemorySketchStore(), FakePhoneUsb(), compiler);
    await tester.tap(find.byTooltip('Code tools'));
    await tester.pumpAndSettle();
    final install = find.text('Download & install Termux');
    await tester.scrollUntilVisible(install.hitTestable(), 125);
    await tester.pumpAndSettle();
    await tester.tap(install);
    await tester.pumpAndSettle();
    expect(compiler.installRequests, 1);
    expect(find.text('Termux already installed'), findsOneWidget);
    expect(install, findsNothing);
    expect(find.text('Copy command & open Termux'), findsOneWidget);
  });

  testWidgets('Code tools detects an existing Termux install on recheck', (
    tester,
  ) async {
    final compiler = FakeCompiler()
      ..termuxInstalled = false
      ..configured = false;
    await _openWorkbench(tester, MemorySketchStore(), FakePhoneUsb(), compiler);
    await tester.tap(find.byTooltip('Code tools'));
    await tester.pumpAndSettle();
    final recheck = find.text('Already installed? Check again');
    await tester.scrollUntilVisible(recheck.hitTestable(), 125);
    await tester.pumpAndSettle();
    compiler.termuxInstalled = true;
    await tester.tap(recheck);
    await tester.pumpAndSettle();
    expect(compiler.installRequests, 0);
    expect(find.text('Termux already installed'), findsOneWidget);
    expect(find.text('Download & install Termux'), findsNothing);
  });

  testWidgets('Library Manager adds an installed header to the sketch once', (
    tester,
  ) async {
    final store = MemorySketchStore();
    await _openWorkbench(
      tester,
      store,
      FakePhoneUsb(),
      FakeCompiler(),
      libraryStore: FakeLibraryStore(),
    );
    await tester.tap(find.byTooltip('Code tools'));
    await tester.pumpAndSettle();
    final libraries = find.text('Libraries');
    await tester.scrollUntilVisible(libraries, 150);
    await tester.tap(libraries);
    await tester.pumpAndSettle();
    expect(find.text('Installed · 1.2.0'), findsOneWidget);
    await tester.tap(find.text('Sensor Kit'));
    await tester.pumpAndSettle();
    final include = find.text('Add #include <SensorKit.h>');
    await tester.tap(include);
    await tester.pump();
    await tester.tap(include);
    await tester.pump();
    final saved = jsonObjects(store.data!['sketches']).single;
    final source = (saved['files'] as JsonObject)['Sketch.ino'] as String;
    expect(source.startsWith('#include <SensorKit.h>\n'), isTrue);
    expect('#include <SensorKit.h>'.allMatches(source), hasLength(1));
  });

  testWidgets(
    'Verify uses the local compiler and Upload flashes the current sketch',
    (tester) async {
      final usb = FakePhoneUsb()..ports = [_device];
      final compiler = FakeCompiler();
      final store = MemorySketchStore()..data = {'phone_board': _uno};
      await _openWorkbench(tester, store, usb, compiler);
      final editor = find.byKey(const ValueKey('arduino-sketch-source'));
      expect(tester.getSize(editor).height, greaterThan(450));
      const source = 'void setup() {}\nvoid loop() {}';
      await tester.enterText(editor, source);
      await tester.pump(const Duration(milliseconds: 500));
      expect(jsonObjects(store.data!['sketches']).single['files'], {
        'Sketch.ino': source,
      });

      await tester.tap(find.byTooltip('Verify'));
      await tester.pumpAndSettle();
      expect(compiler.verified.single.sketch.files['Sketch.ino'], source);
      expect(find.text('Compilation passed.'), findsOneWidget);
      expect(find.byType(Dialog), findsNothing);

      await tester.enterText(editor, '$source\n// changed');
      await tester.tap(find.byTooltip('Upload'));
      await tester.pumpAndSettle();
      expect(
        compiler.verified.last.sketch.files['Sketch.ino'],
        '$source\n// changed',
      );
      expect(compiler.verified, hasLength(2));
      expect(usb.flashed, isEmpty);
      await tester.tap(find.text('Upload'));
      await tester.pumpAndSettle();
      expect(usb.flashed.single, (
        device: _device,
        fqbn: _uno,
        hex: ':00000001FF',
      ));
      expect(find.text('Uploaded to Arduino Uno.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'compiler setup stays in Code tools and unavailable Verify opens no popup',
    (tester) async {
      final usb = FakePhoneUsb()..ports = [_device];
      final compiler = FakeCompiler()..configured = false;
      await _openWorkbench(
        tester,
        MemorySketchStore()..data = {'phone_board': _uno},
        usb,
        compiler,
      );
      await tester.tap(find.byTooltip('Verify'));
      await tester.pumpAndSettle();
      expect(find.text('Set up the compiler in Code tools.'), findsOneWidget);
      expect(find.byType(Dialog), findsNothing);
      await tester.tap(find.byTooltip('Code tools'));
      await tester.pumpAndSettle();
      final setup = find.text('Set up compiler');
      await tester.scrollUntilVisible(setup.hitTestable(), 100);
      await tester.pumpAndSettle();
      await tester.tap(setup);
      await tester.pumpAndSettle();
      expect(compiler.configured, isTrue);
      expect(find.text('Ready to verify on this phone.'), findsOneWidget);
    },
  );

  testWidgets(
    'Code tools reconnects USB and Serial Monitor uses the saved baud',
    (tester) async {
      final usb = FakePhoneUsb();
      final store = MemorySketchStore();
      await _openWorkbench(tester, store, usb, FakeCompiler());
      await tester.tap(find.byTooltip('Code tools'));
      await tester.pumpAndSettle();
      expect(find.text('No USB device detected'), findsOneWidget);

      usb.ports = [_device];
      usb.changed.add(null);
      await tester.pumpAndSettle();
      expect(find.text(_device.name), findsOneWidget);
      await tester.tap(find.byType(DropdownButton2<ArduinoBoard>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('ESP32 DevKit V1').last);
      await tester.pumpAndSettle();
      await tester.tap(find.byType(DropdownButton2<int>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('57600 baud').last);
      await tester.pumpAndSettle();
      expect(store.data?['phone_board'], 'esp32:esp32:esp32doit-devkit-v1');
      expect(store.data?['phone_baud'], 57600);
      await tester.tap(find.text('Serial Monitor'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Open port'));
      await tester.pumpAndSettle();
      expect(usb.session, (device: _device, baud: 57600));
      usb.received.add('ESP32 ready\n');
      await tester.pumpAndSettle();
      expect(find.text('ESP32 ready\n'), findsOneWidget);
      await tester.enterText(find.byType(TextFormField), 'hello');
      await tester.tap(find.text('Send'));
      await tester.pumpAndSettle();
      expect(usb.writes, ['hello\n']);

      await usb.disconnect();
      usb.ports = [];
      usb.changed.add(null);
      await tester.pumpAndSettle();
      expect(find.textContaining('USB disconnected.'), findsOneWidget);
      expect(find.text('Open port'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
