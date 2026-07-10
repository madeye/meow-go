import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../l10n/strings.dart';
import '../models/runtime_config.dart';
import '../services/mihomo_api.dart';
import '../services/vpn_channel.dart';
import 'per_app_proxy_screen.dart';
import 'logs_screen.dart';
import 'diagnostics_screen.dart';

typedef GetConfigsFn = Future<RuntimeConfig> Function();
typedef PatchConfigsFn = Future<void> Function(Map<String, dynamic> patch);

class SettingsScreen extends StatefulWidget {
  // Test injection (null = use MihomoApi.instance)
  final GetConfigsFn? getConfigsOverride;
  final PatchConfigsFn? patchConfigsOverride;

  const SettingsScreen({
    super.key,
    this.getConfigsOverride,
    this.patchConfigsOverride,
  });

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  static const _method = MethodChannel('io.github.madeye.meow/vpn');

  bool _allowLan = false;
  bool _ipv6 = false;
  String? _version;
  String? _appVersion;
  int? _memInuse;
  int? _memOsLimit;
  String _dohServer = '';

  @override
  void initState() {
    super.initState();
    _loadConfig();
    _loadMeta();
    _loadDohServer();
  }

  Future<void> _loadDohServer() async {
    try {
      final server = await VpnChannel.instance.getDohServer();
      if (mounted) setState(() => _dohServer = server);
    } catch (_) {}
  }

  Future<void> _loadMeta() async {
    // App version (what the user expects under "Version")
    try {
      final v = await _method.invokeMethod<String>('getAppVersion');
      if (mounted) setState(() => _appVersion = v);
    } catch (_) {}
    // Embedded engine version
    try {
      final v = await _method.invokeMethod<String>('getVersion');
      if (mounted) setState(() => _version = v);
    } catch (_) {}
    // Memory (only available when VPN is connected)
    try {
      final mem = await MihomoApi.instance.getMemory();
      if (mounted) {
        setState(() {
          _memInuse = mem.inuse;
          _memOsLimit = mem.oslimit;
        });
      }
    } catch (_) {}
  }

  Future<void> _loadConfig() async {
    try {
      final getConfigs =
          widget.getConfigsOverride ?? MihomoApi.instance.getConfigs;
      final config = await getConfigs();
      if (mounted) {
        setState(() {
          _allowLan = config.allowLan;
          _ipv6 = config.ipv6;
        });
      }
    } catch (_) {}
  }

  Future<void> _patch(Map<String, dynamic> patch) async {
    final patchFn =
        widget.patchConfigsOverride ?? MihomoApi.instance.patchConfigs;
    await patchFn(patch);
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(s.settings)),
      body: ListView(
        children: [
          _SectionHeader(s.general),
          ListTile(
            leading: const Icon(Icons.info_outline),
            title: Text(s.version),
            subtitle: Text(_appVersion ?? s.versionUnavailable),
          ),
          ListTile(
            leading: const Icon(Icons.memory),
            title: Text(s.engine),
            subtitle: Text(_version ?? s.versionUnavailable),
          ),
          ListTile(
            leading: const Icon(Icons.apps),
            title: Text(s.perAppProxy),
            subtitle: Text(s.perAppProxyDesc),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const PerAppProxyScreen()),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.article_outlined),
            title: Text(s.logs),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const LogsScreen()),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.monitor_heart_outlined),
            title: Text(s.diagnostics),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const DiagnosticsScreen()),
            ),
          ),
          _SectionHeader(s.runtimeConfig),
          SwitchListTile(
            key: const Key('switch_allow_lan'),
            secondary: const Icon(Icons.lan_outlined),
            title: Text(s.allowLan),
            subtitle: Text(s.allowLanDesc),
            value: _allowLan,
            onChanged: (v) {
              final prev = _allowLan;
              setState(() => _allowLan = v);
              _patch({'allow-lan': v}).catchError((_) {
                if (mounted) setState(() => _allowLan = prev);
              });
            },
          ),
          SwitchListTile(
            key: const Key('switch_ipv6'),
            secondary: const Icon(Icons.travel_explore),
            title: Text(s.ipv6),
            subtitle: Text(s.ipv6Desc),
            value: _ipv6,
            onChanged: (v) {
              final prev = _ipv6;
              setState(() => _ipv6 = v);
              _patch({'ipv6': v}).catchError((_) {
                if (mounted) setState(() => _ipv6 = prev);
              });
            },
          ),
          _SectionHeader(s.network),
          ListTile(
            leading: const Icon(Icons.dns),
            title: Text(s.dnsServer),
            subtitle: Text(_dohServer.isEmpty ? s.dohDefault : _dohServer),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _showDohDialog(s),
          ),
          ListTile(
            leading: const Icon(Icons.hub),
            title: Text(s.mixedPort),
            subtitle: Text(s.mixedPortDesc),
          ),
          ListTile(
            leading: const Icon(Icons.api),
            title: Text(s.apiController),
            subtitle: Text(s.apiAddr),
          ),
          _SectionHeader(s.about),
          if (_memInuse != null && _memOsLimit != null)
            ListTile(
              leading: const Icon(Icons.memory),
              title: Text(s.memoryUsage),
              subtitle: Text(s.memoryStats(_memInuse!, _memOsLimit!)),
            ),
          ListTile(
            leading: const Icon(Icons.code),
            title: Text(s.sourceCode),
            subtitle: Text(s.sourceCodeUrl),
            onTap: () {},
          ),
        ],
      ),
    );
  }

  Future<void> _showDohDialog(S s) async {
    final controller = TextEditingController(text: _dohServer);
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          title: Text(s.dohDialogTitle),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextButton.icon(
                icon: const Icon(Icons.restore),
                label: Text(s.dohDefault),
                onPressed: () => Navigator.pop(ctx, ''),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: controller,
                decoration: InputDecoration(
                  labelText: s.dohCustom,
                  hintText: s.dohHint,
                  border: const OutlineInputBorder(),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(s.cancel),
            ),
            FilledButton(
              onPressed: () {
                final url = controller.text.trim();
                if (url.isNotEmpty && !url.startsWith('https://')) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(s.dohInvalidUrl)),
                  );
                  return;
                }
                Navigator.pop(ctx, url);
              },
              child: Text(s.save),
            ),
          ],
        );
      },
    );

    if (result != null) {
      setState(() => _dohServer = result);
      try {
        await VpnChannel.instance.setDohServer(result);
      } catch (_) {}
    }
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;
  const _SectionHeader(this.title);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
      child: Text(
        title,
        style: TextStyle(
          color: Theme.of(context).colorScheme.primary,
          fontWeight: FontWeight.w600,
          fontSize: 13,
        ),
      ),
    );
  }
}
