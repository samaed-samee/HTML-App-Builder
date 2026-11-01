import 'package:flutter/material.dart';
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
        title: const Text('Add Custom Plugin'),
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
                  labelText: 'Package Name',
                  hintText: 'e.g. @capacitor-community/barcode-scanner',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: permCtrl,
                decoration: const InputDecoration(
                  labelText: 'Permissions (comma separated)',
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
      return p.name.toLowerCase().contains(_filter.toLowerCase()) ||
          p.packageName.toLowerCase().contains(_filter.toLowerCase());
    }).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Capacitor 8 Plugins'),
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
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: TextField(
              decoration: const InputDecoration(
                hintText: 'Filter indexed plugins...',
                prefixIcon: Icon(Icons.search, size: 20),
                contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              ),
              onChanged: (val) => setState(() => _filter = val),
            ),
          ),
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              itemCount: filtered.length,
              itemBuilder: (context, idx) {
                final plugin = filtered[idx];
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
                                    color: AppTheme.secondaryIndigo.withValues(alpha: 0.12),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: const Icon(Icons.extension, color: AppTheme.secondaryIndigo, size: 20),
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
                                      style: const TextStyle(color: AppTheme.mutedText, fontSize: 12),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                            Switch(
                              value: plugin.isEnabled,
                              activeThumbColor: AppTheme.primarySky,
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
                          style: const TextStyle(color: AppTheme.mutedText, fontSize: 13),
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
              },
            ),
          ),
        ],
      ),
    );
  }
}

