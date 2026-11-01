import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../core/config/app_theme.dart';
import '../domain/builtin_plugins.dart';
import '../domain/plugin_model.dart';

class PluginsScreen extends StatefulWidget {
  const PluginsScreen({super.key});

  @override
  State<PluginsScreen> createState() => _PluginsScreenState();
}

class _PluginsScreenState extends State<PluginsScreen> {
  late List<CapacitorPluginModel> _plugins;
  String _filter = '';
  String _selectedCategory = 'all';
  bool _isGuideExpanded = true;

  @override
  void initState() {
    super.initState();
    _plugins = List.from(BuiltinPlugins.list);
  }

  void _showAddCustomPluginDialog() {
    final nameCtrl = TextEditingController();
    final pkgCtrl = TextEditingController();
    final permCtrl = TextEditingController();

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.add_box_outlined, color: AppTheme.primarySky, size: 22),
            SizedBox(width: 10),
            Text('Add Custom Plugin'),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(
                  labelText: 'Plugin Name',
                  hintText: 'e.g. Barcode Scanner',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: pkgCtrl,
                decoration: const InputDecoration(
                  labelText: 'npm Package Name',
                  hintText: 'e.g. @capacitor-community/barcode-scanner',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: permCtrl,
                decoration: const InputDecoration(
                  labelText: 'Required Android Permissions',
                  hintText: 'e.g. android.permission.CAMERA',
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              final name = nameCtrl.text.trim();
              final pkg = pkgCtrl.text.trim();
              if (name.isNotEmpty && pkg.isNotEmpty) {
                final perms = permCtrl.text
                    .split(',')
                    .map((s) => s.trim())
                    .where((s) => s.isNotEmpty)
                    .toList();

                setState(() {
                  _plugins.add(
                    CapacitorPluginModel(
                      id: 'custom_${DateTime.now().millisecondsSinceEpoch}',
                      name: name,
                      packageName: pkg,
                      version: '^1.0.0',
                      description: 'Custom added Capacitor plugin.',
                      requiredPermissions: perms,
                      isBuiltin: false,
                      isEnabled: true,
                    ),
                  );
                });
                Navigator.pop(ctx);
                AppToast.show(context, 'Plugin "$name" added to registry!');
              }
            },
            child: const Text('Add Plugin'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _plugins.where((p) {
      final matchesSearch = p.name.toLowerCase().contains(_filter.toLowerCase()) ||
          p.packageName.toLowerCase().contains(_filter.toLowerCase());
      if (!matchesSearch) return false;

      if (_selectedCategory == 'custom') return !p.isBuiltin;
      if (_selectedCategory == 'enabled') return p.isEnabled;
      return true;
    }).toList();

    return Scaffold(
      backgroundColor: AppTheme.surfaceBg(context),
      appBar: AppBar(
        title: const Text('Capacitor Plugins & APIs'),
        actions: [
          IconButton(
            tooltip: 'Add Custom Plugin',
            icon: const Icon(Icons.add_box_outlined),
            onPressed: _showAddCustomPluginDialog,
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Column(
        children: [
          // Search & Filter Header
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
            child: TextField(
              decoration: const InputDecoration(
                hintText: 'Search indexed plugins...',
                prefixIcon: Icon(Icons.search, size: 20),
                contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              ),
              onChanged: (val) => setState(() => _filter = val),
            ),
          ),

          // Category Chips
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: Row(
              children: [
                _buildFilterChip('all', 'All (${_plugins.length})'),
                const SizedBox(width: 8),
                _buildFilterChip(
                  'enabled',
                  'Enabled (${_plugins.where((p) => p.isEnabled).length})',
                ),
                const SizedBox(width: 8),
                _buildFilterChip(
                  'custom',
                  'Custom (${_plugins.where((p) => !p.isBuiltin).length})',
                ),
              ],
            ),
          ),

          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 90),
              children: [
                // Interactive Plugin User Guide Card
                _buildPluginGuideCard(context),
                const SizedBox(height: 12),

                // Plugin Cards
                ...filtered.map((plugin) => _buildPluginCard(context, plugin)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterChip(String key, String label) {
    final isSelected = _selectedCategory == key;
    return ChoiceChip(
      label: Text(label),
      selected: isSelected,
      onSelected: (_) => setState(() => _selectedCategory = key),
    );
  }

  Widget _buildPluginGuideCard(BuildContext context) {
    return Card(
      child: Column(
        children: [
          ListTile(
            leading: Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: AppTheme.primarySky.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Icon(Icons.school_outlined, color: AppTheme.primarySky, size: 20),
            ),
            title: const Text(
              'How to Use Plugins in Your HTML/JS Code',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
            ),
            subtitle: Text(
              'Learn how to invoke native Android features directly from web code.',
              style: TextStyle(color: AppTheme.textMuted(context), fontSize: 12),
            ),
            trailing: IconButton(
              icon: Icon(
                _isGuideExpanded ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down,
              ),
              onPressed: () => setState(() => _isGuideExpanded = !_isGuideExpanded),
            ),
          ),
          if (_isGuideExpanded) ...[
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    '1. Standard Web APIs Work Out-of-the-Box:',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Features like Camera and Microphone work with standard HTML5 Web APIs without extra imports:\nnavigator.mediaDevices.getUserMedia({ video: true, audio: true })',
                    style: TextStyle(color: AppTheme.textMuted(context), fontSize: 12),
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    '2. Calling Capacitor Plugins in JavaScript:',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                  ),
                  const SizedBox(height: 6),
                  _buildCodeSnippet(
                    '// Example: Haptics (Vibration)\nawait window.Capacitor.Plugins.Haptics.vibrate();\n\n// Example: Geolocation\nconst pos = await window.Capacitor.Plugins.Geolocation.getCurrentPosition();\nconsole.log(pos.coords.latitude, pos.coords.longitude);',
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'When enabled, HTML App Builder automatically merges the plugin\'s Java bytecode, native libraries, and Android manifest permissions into your compiled APK.',
                    style: TextStyle(color: AppTheme.textMuted(context), fontSize: 12),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildCodeSnippet(String code) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppTheme.isDark(context) ? const Color(0xFF0B0F19) : const Color(0xFFF1F5F9),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppTheme.borderCol(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'JavaScript',
                style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: AppTheme.mutedText),
              ),
              InkWell(
                onTap: () {
                  Clipboard.setData(ClipboardData(text: code));
                  AppToast.show(context, 'Code snippet copied!');
                },
                child: const Row(
                  children: [
                    Icon(Icons.copy, size: 12, color: AppTheme.primarySky),
                    SizedBox(width: 4),
                    Text('Copy', style: TextStyle(fontSize: 11, color: AppTheme.primarySky, fontWeight: FontWeight.bold)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            code,
            style: const TextStyle(fontFamily: 'monospace', fontSize: 11),
          ),
        ],
      ),
    );
  }

  Widget _buildPluginCard(BuildContext context, CapacitorPluginModel plugin) {
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: (plugin.isEnabled ? AppTheme.primarySky : AppTheme.secondaryIndigo)
                            .withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Icon(
                        Icons.extension,
                        color: plugin.isEnabled ? AppTheme.primarySky : AppTheme.secondaryIndigo,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          plugin.name,
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                        ),
                        Text(
                          plugin.packageName,
                          style: TextStyle(
                            color: AppTheme.textMuted(context),
                            fontSize: 12,
                            fontFamily: 'monospace',
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                Switch(
                  value: plugin.isEnabled,
                  onChanged: (val) {
                    setState(() {
                      final i = _plugins.indexWhere((p) => p.id == plugin.id);
                      if (i != -1) {
                        _plugins[i] = _plugins[i].copyWith(isEnabled: val);
                      }
                    });
                  },
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              plugin.description,
              style: TextStyle(color: AppTheme.textMuted(context), fontSize: 13),
            ),
            if (plugin.requiredPermissions.isNotEmpty) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: plugin.requiredPermissions.map((perm) {
                  return Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: AppTheme.primarySky.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(color: AppTheme.primarySky.withValues(alpha: 0.3)),
                    ),
                    child: Text(
                      perm.split('.').last,
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppTheme.primarySky,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  );
                }).toList(),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
