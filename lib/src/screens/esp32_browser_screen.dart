import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';
import '../commons/btn/custom_btn.dart';
import '../commons/custom_form_field.dart';
import '../helper/app_toasting.dart';
import '../helper/app_validator.dart';
import '../theme/app_colors.dart';

class Esp32BrowserScreen extends StatefulWidget {
  final String ip;
  final int port;

  const Esp32BrowserScreen({super.key, required this.ip, required this.port});

  static Future<void> open(
    BuildContext context, {
    required String ip,
    required int port,
  }) {
    return Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => Esp32BrowserScreen(ip: ip, port: port),
      ),
    );
  }

  @override
  State<Esp32BrowserScreen> createState() => _Esp32BrowserScreenState();
}

class _Esp32BrowserScreenState extends State<Esp32BrowserScreen> {
  final _addressForm = GlobalKey<FormState>();
  late final TextEditingController _urlController;
  late String _activeAddress;
  int _requestId = 0;
  bool _isLoading = false;
  String? _responseBody;
  int? _statusCode;
  int? _latencyMs;
  String? _errorMessage;

  String get _homeAddress => 'http://${widget.ip}:${widget.port}/';

  @override
  void initState() {
    super.initState();
    _activeAddress = _homeAddress;
    _urlController = TextEditingController(text: _activeAddress);
    _fetchAddress(_activeAddress);
  }

  @override
  void dispose() {
    _urlController.dispose();
    super.dispose();
  }

  Uri? _parseAddress(String address) {
    final input = Uri.tryParse(address.trim());
    if (input == null) return null;

    final uri = input.hasScheme
        ? input
        : Uri.tryParse(_homeAddress)?.resolveUri(input);
    if (uri == null ||
        uri.host.isEmpty ||
        (!uri.isScheme('http') && !uri.isScheme('https'))) {
      return null;
    }
    return uri;
  }

  String? _validateAddress(String? address) {
    return AppValidator.notEmptyValidator(address, 'Enter a URL or path') ??
        (_parseAddress(address!) == null ? 'Enter a valid web address' : null);
  }

  void _submitAddress() {
    if (_addressForm.currentState?.validate() != true) return;
    FocusScope.of(context).unfocus();
    _fetchAddress(_urlController.text);
  }

  Future<void> _launchInAppBrowser() async {
    if (_addressForm.currentState?.validate() != true) return;
    final uri = _parseAddress(_urlController.text)!;
    FocusScope.of(context).unfocus();

    try {
      final supported = await supportsLaunchMode(LaunchMode.inAppBrowserView);
      if (!mounted) return;
      if (supported &&
          await launchUrl(uri, mode: LaunchMode.inAppBrowserView)) {
        return;
      }
    } catch (error) {
      debugPrint('Could not open the in-app browser: $error');
    }

    if (!mounted) return;
    try {
      if (await launchUrl(uri, mode: LaunchMode.externalApplication)) return;
    } catch (error) {
      debugPrint('Could not open the external browser: $error');
    }
    if (mounted) AppToasting.showErrorToast('Could not open the browser');
  }

  Future<void> _fetchAddress(String address) async {
    final uri = _parseAddress(address);
    if (uri == null) {
      setState(() => _errorMessage = 'Enter a valid ESP32 web address.');
      return;
    }

    final requestId = ++_requestId;
    final stopwatch = Stopwatch()..start();
    final normalizedAddress = uri.toString();
    if (_urlController.text != normalizedAddress) {
      _urlController.text = normalizedAddress;
    }
    setState(() {
      _activeAddress = normalizedAddress;
      _isLoading = true;
      _errorMessage = null;
      _statusCode = null;
      _latencyMs = null;
      _responseBody = null;
    });

    try {
      final response = await http.get(uri).timeout(const Duration(seconds: 4));
      if (!mounted || requestId != _requestId) return;
      setState(() {
        _isLoading = false;
        _statusCode = response.statusCode;
        _latencyMs = stopwatch.elapsedMilliseconds;
        _responseBody = response.body;
      });
    } catch (_) {
      if (!mounted || requestId != _requestId) return;
      setState(() {
        _isLoading = false;
        _latencyMs = stopwatch.elapsedMilliseconds;
        _errorMessage =
            'Could not reach the ESP32 server. Check the Wi-Fi connection and address.';
      });
    }
  }

  Future<void> _copyResponse() async {
    final response = _responseBody;
    if (response == null || response.isEmpty) return;

    await Clipboard.setData(ClipboardData(text: response));
    if (mounted) AppToasting.showSuccessToast('Response copied');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'ESP32 Browser',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        bottom: PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(color: AppColors.of(context).border, height: 1),
        ),
      ),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                _buildAddressCard(),
                const SizedBox(height: 16),
                Text(
                  'Endpoints',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    _buildEndpointChip('/', 'Home'),
                    _buildEndpointChip('/ping', 'Ping'),
                    _buildEndpointChip('/status', 'Status'),
                    _buildEndpointChip('/cmd?c=1', 'LED on'),
                    _buildEndpointChip('/cmd?c=0', 'LED off'),
                  ],
                ),
                const SizedBox(height: 16),
                _buildResponseHeader(),
                const SizedBox(height: 8),
                _buildResponseBody(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildAddressCard() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.of(context).cardBackground,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.of(context).border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Form(
            key: _addressForm,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: CustomFormField(
                    controller: _urlController,
                    validator: _validateAddress,
                    keyboardType: TextInputType.url,
                    textInputAction: TextInputAction.go,
                    hintText: _homeAddress,
                    fillColor: AppColors.of(context).appBackground,
                    borderColor: AppColors.of(context).border,
                    constraints: const BoxConstraints(minHeight: 44),
                    onSubmit: (_) => _submitAddress(),
                  ),
                ),
                const SizedBox(width: 8),
                CustomBtn(
                  onTap: _submitAddress,
                  text: 'Go',
                  height: 44,
                  radius: 10,
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              CustomBtn(
                onTap: _launchInAppBrowser,
                text: 'Open page',
                prefix: const Icon(Icons.open_in_browser_rounded, size: 18),
                height: 44,
                radius: 10,
              ),
              CustomBtn(
                onTap: _isLoading ? null : () => _fetchAddress(_activeAddress),
                text: 'Refresh',
                prefix: Icon(
                  Icons.refresh_rounded,
                  size: 18,
                  color: AppColors.of(context).primaryText,
                ),
                bgColor: AppColors.of(context).cardBackground,
                borderColor: AppColors.of(context).border,
                borderWidth: 1,
                height: 44,
                radius: 10,
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: AppColors.of(context).primaryText,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildResponseHeader() {
    final palette = AppColors.of(context);
    final statusCode = _statusCode;
    final status = switch (statusCode) {
      final int code => 'HTTP $code',
      null when _isLoading => 'Loading',
      null => 'Connection error',
    };
    final success = statusCode != null && statusCode >= 200 && statusCode < 300;

    return Wrap(
      spacing: 10,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text('Response', style: Theme.of(context).textTheme.titleMedium),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: success ? palette.lightGreen : palette.lightOrange,
            borderRadius: BorderRadius.circular(6),
          ),
          child: Text(
            status,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: success ? palette.successGreen : palette.warningAmber,
            ),
          ),
        ),
        if (_latencyMs != null) Text('$_latencyMs ms'),
        if (_responseBody?.isNotEmpty == true)
          CustomBtn(
            onTap: _copyResponse,
            text: 'Copy',
            prefix: Icon(
              Icons.copy_rounded,
              size: 14,
              color: AppColors.of(context).primaryText,
            ),
            bgColor: AppColors.of(context).cardBackground,
            borderColor: AppColors.of(context).border,
            borderWidth: 1,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: AppColors.of(context).primaryText,
            ),
          ),
      ],
    );
  }

  Widget _buildResponseBody() {
    final content =
        _errorMessage ??
        (_responseBody?.isNotEmpty == true ? _responseBody! : 'Empty response');

    return Container(
      width: double.infinity,
      constraints: const BoxConstraints(minHeight: 240),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF1E293B),
        borderRadius: BorderRadius.circular(12),
      ),
      child: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : SelectableText(
              content,
              style: TextStyle(
                fontSize: 12,
                color: _errorMessage == null
                    ? const Color(0xFFF8FAFC)
                    : const Color(0xFFFCA5A5),
                height: 1.45,
              ),
            ),
    );
  }

  Widget _buildEndpointChip(String path, String label) {
    return ChoiceChip(
      label: Text(label),
      selected: _activeAddress == _parseAddress(path)?.toString(),
      selectedColor: AppColors.of(context).lightOrange,
      onSelected: (selected) {
        if (selected) _fetchAddress(path);
      },
    );
  }
}
