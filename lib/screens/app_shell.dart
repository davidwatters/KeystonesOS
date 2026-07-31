import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../models/printer_file.dart';
import '../models/printer_state.dart';
import '../moonraker/moonraker_client.dart';
import '../services/printer_manager.dart';
import '../theme/keystones_theme.dart';
import '../theme/theme_controller.dart';
import '../widgets/camera_stream_view.dart';
import '../widgets/metric_tile.dart';
import '../widgets/section_card.dart';
import 'add_printer_dialog.dart';

class AppShell extends StatefulWidget {
  const AppShell({super.key, required this.manager, required this.themeController});
  final PrinterManager manager;
  final ThemeController themeController;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int page = 0;
  final pageNames = const [
    'Dashboard', 'Print', 'Files', 'Temperatures', 'Fans', 'Movement',
    'Filament', 'Calibration', 'Camera', 'Console', 'Macros', 'Settings', 'About',
  ];
  final icons = const [
    Icons.dashboard_rounded, Icons.print_rounded, Icons.folder_rounded,
    Icons.thermostat_rounded, Icons.air_rounded, Icons.open_with_rounded, Icons.view_in_ar_rounded,
    Icons.tune_rounded, Icons.videocam_rounded, Icons.terminal_rounded,
    Icons.bolt_rounded, Icons.settings_rounded, Icons.info_outline_rounded,
  ];

  @override
  void initState() {
    super.initState();
    widget.manager.addListener(_refresh);
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    widget.manager.removeListener(_refresh);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final manager = widget.manager;
    final client = manager.selectedClient;
    final width = MediaQuery.sizeOf(context).width;
    // Native Android tablets should keep the mobile drawer/bottom navigation.
    // The desktop navigation rail is reserved for the web build.
    final wide = kIsWeb && width >= 900;
    final compact = width < 600;

    return Scaffold(
      drawer: !wide && manager.profiles.isNotEmpty ? _mobileDrawer(context) : null,
      appBar: AppBar(
        titleSpacing: compact ? 0 : NavigationToolbar.kMiddleSpacing,
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: Image.asset('assets/branding/keystonesos_mark.png', width: 28, height: 28),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                compact ? 'KeystonesOS' : 'KeystonesOS · ${pageNames[page]}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        actions: [
          if (manager.profiles.isNotEmpty && wide)
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 240),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  value: manager.selectedId,
                  isExpanded: true,
                  items: manager.profiles
                      .map((p) => DropdownMenuItem(
                            value: p.id,
                            child: Text(p.name, overflow: TextOverflow.ellipsis),
                          ))
                      .toList(),
                  onChanged: (id) {
                    if (id != null) manager.select(id);
                  },
                ),
              ),
            ),
          if (manager.profiles.isNotEmpty && !wide)
            PopupMenuButton<String>(
              tooltip: 'Select printer',
              icon: const Icon(Icons.print_rounded),
              initialValue: manager.selectedId,
              onSelected: manager.select,
              itemBuilder: (context) => manager.profiles
                  .map((p) => PopupMenuItem<String>(
                        value: p.id,
                        child: Row(
                          children: [
                            if (p.id == manager.selectedId) ...[
                              const Icon(Icons.check_rounded, size: 18),
                              const SizedBox(width: 8),
                            ],
                            Expanded(child: Text(p.name, overflow: TextOverflow.ellipsis)),
                          ],
                        ),
                      ))
                  .toList(),
            ),
          if (client != null) ...[
            IconButton(
              onPressed: () => _confirmFirmwareReset(client),
              icon: const Icon(Icons.restart_alt_rounded),
              tooltip: 'Firmware reset',
            ),
            IconButton(
              onPressed: () => _confirmEmergencyStop(client),
              style: IconButton.styleFrom(
                foregroundColor: KeystonesTheme.danger,
              ),
              icon: const Icon(Icons.stop_circle_rounded),
              tooltip: 'Emergency stop',
            ),
          ],
          IconButton(
            onPressed: _addPrinter,
            icon: const Icon(Icons.add_rounded),
            tooltip: 'Add printer',
          ),
          if (!compact) const SizedBox(width: 8),
        ],
      ),
      body: manager.profiles.isEmpty
          ? _EmptyState(onAdd: _addPrinter)
          : Row(
              children: [
                if (wide)
                  NavigationRail(
                    extended: width >= 1250,
                    selectedIndex: page,
                    onDestinationSelected: (value) => setState(() => page = value),
                    destinations: List.generate(
                      pageNames.length,
                      (i) => NavigationRailDestination(
                        icon: Icon(icons[i]),
                        label: Text(pageNames[i]),
                      ),
                    ),
                  ),
                Expanded(child: _page(client)),
              ],
            ),
      bottomNavigationBar: !wide && manager.profiles.isNotEmpty
          ? NavigationBar(
              height: 72,
              labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
              selectedIndex: page < 5 ? page : 0,
              onDestinationSelected: (value) => setState(() => page = value),
              destinations: const [
                NavigationDestination(icon: Icon(Icons.dashboard_rounded), label: 'Home'),
                NavigationDestination(icon: Icon(Icons.print_rounded), label: 'Print'),
                NavigationDestination(icon: Icon(Icons.folder_rounded), label: 'Files'),
                NavigationDestination(icon: Icon(Icons.thermostat_rounded), label: 'Temps'),
                NavigationDestination(icon: Icon(Icons.air_rounded), label: 'Fans'),
              ],
            )
          : null,
    );
  }

  Widget _mobileDrawer(BuildContext context) {
    final manager = widget.manager;
    return NavigationDrawer(
      selectedIndex: page,
      onDestinationSelected: (value) {
        Navigator.of(context).pop();
        setState(() => page = value);
      },
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(28, 24, 20, 12),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Image.asset('assets/branding/keystonesos_mark.png', width: 44, height: 44),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('KeystonesOS', style: Theme.of(context).textTheme.titleLarge),
                    Text(
                      manager.selectedClient?.profile.name ?? 'No printer selected',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const Divider(),
        ...List.generate(
          pageNames.length,
          (i) => NavigationDrawerDestination(
            icon: Icon(icons[i]),
            selectedIcon: Icon(icons[i]),
            label: Text(pageNames[i]),
          ),
        ),
        const SizedBox(height: 16),
      ],
    );
  }

  Widget _page(MoonrakerClient? client) {
    if (client == null) return const Center(child: Text('No printer selected'));
    return switch (page) {
      0 => DashboardPage(client: client),
      1 => PrintPage(client: client),
      2 => FilesPage(client: client),
      3 => TemperaturesPage(client: client),
      4 => FansPage(client: client),
      5 => MovementPage(client: client),
      6 => FilamentPage(client: client),
      7 => CalibrationPage(client: client),
      8 => CameraPage(client: client),
      9 => ConsolePage(client: client),
      10 => MacrosPage(client: client),
      11 => SettingsPage(manager: widget.manager, client: client, themeController: widget.themeController),
      _ => const AboutPage(),
    };
  }

  Future<void> _confirmFirmwareReset(MoonrakerClient client) async {
    final confirmed = await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: const Text('Reset Klipper firmware?'),
            content: const Text(
              'This sends FIRMWARE_RESTART to the selected printer. '
              'The printer will briefly disconnect while Klipper restarts.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('Cancel'),
              ),
              FilledButton.icon(
                onPressed: () => Navigator.pop(dialogContext, true),
                icon: const Icon(Icons.restart_alt_rounded),
                label: const Text('Reset'),
              ),
            ],
          ),
        ) ??
        false;

    if (!confirmed) return;
    try {
      await client.firmwareRestart();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Firmware reset failed: $error')),
      );
    }
  }

  Future<void> _confirmEmergencyStop(MoonrakerClient client) async {
    final confirmed = await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: const Text('Emergency stop?'),
            content: const Text(
              'This immediately shuts down Klipper on the selected printer. '
              'A firmware reset will be required before printing again.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('Cancel'),
              ),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: KeystonesTheme.danger,
                ),
                onPressed: () => Navigator.pop(dialogContext, true),
                icon: const Icon(Icons.stop_circle_rounded),
                label: const Text('E-STOP'),
              ),
            ],
          ),
        ) ??
        false;

    if (!confirmed) return;
    try {
      await client.emergencyStop();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Emergency stop failed: $error')),
      );
    }
  }

  Future<void> _addPrinter() async {
    final result = await showDialog<(String, String)>(context: context, builder: (_) => const AddPrinterDialog());
    if (result == null) return;
    try {
      await widget.manager.addPrinter(result.$1, result.$2);
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$error')));
    }
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.onAdd});
  final VoidCallback onAdd;
  @override
  Widget build(BuildContext context) => Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(24),
          child: Image.asset('assets/branding/keystonesos_icon.png', width: 150, height: 150),
        ),
        const SizedBox(height: 18),
        Text('Welcome to KeystonesOS', style: Theme.of(context).textTheme.headlineMedium),
        const SizedBox(height: 8),
        const Text('Add a Moonraker printer to begin.'),
        const SizedBox(height: 18),
        FilledButton.icon(onPressed: onAdd, icon: const Icon(Icons.add), label: const Text('Add printer')),
      ]));
}

class PageFrame extends StatelessWidget {
  const PageFrame({super.key, required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => ListView(padding: const EdgeInsets.all(18), children: children);
}

class ConnectionBanner extends StatelessWidget {
  const ConnectionBanner({super.key, required this.client});
  final MoonrakerClient client;
  @override
  Widget build(BuildContext context) {
    final s = client.state;
    final color = s.isReady ? KeystonesTheme.success : s.connection == PrinterConnection.error ? KeystonesTheme.danger : KeystonesTheme.warning;
    return SectionCard(child: Row(children: [
      Icon(s.isReady ? Icons.cloud_done : Icons.cloud_sync, color: color),
      const SizedBox(width: 12),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(client.profile.name, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
        Text(s.connectionMessage, style: TextStyle(color: color)),
        Text('Klipper ${s.klipperVersion.isEmpty ? s.klippyState : s.klipperVersion} · Moonraker ${s.moonrakerVersion}'),
      ])),
      IconButton(onPressed: client.connect, icon: const Icon(Icons.refresh), tooltip: 'Reconnect'),
    ]));
  }
}

class DashboardPage extends StatefulWidget {
  const DashboardPage({super.key, required this.client});
  final MoonrakerClient client;

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  MoonrakerClient get client => widget.client;

  @override
  Widget build(BuildContext context) {
    final s = client.state;
    return PageFrame(children: [
      ConnectionBanner(client: client),
      const SizedBox(height: 14),
      LayoutBuilder(builder: (context, box) {
        final columns = box.maxWidth > 1100 ? 4 : box.maxWidth > 650 ? 2 : 1;
        return GridView.count(
          crossAxisCount: columns,
          childAspectRatio: 2.05,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
          children: [
            MetricTile(
              icon: Icons.local_fire_department,
              label: 'Hotend',
              value: '${s.extruder.actual.toStringAsFixed(1)}°',
              subtitle: 'Target ${s.extruder.target.toStringAsFixed(0)}° · Tap to set',
              progress: s.extruder.power,
              onTap: () => _showTemperatureDialog(
                heater: 'extruder',
                title: 'Hotend temperature',
                actual: s.extruder.actual,
                target: s.extruder.target,
                presets: const [0, 180, 200, 215, 230, 245],
                maximum: 300,
              ),
            ),
            MetricTile(
              icon: Icons.grid_on,
              label: 'Bed',
              value: '${s.bed.actual.toStringAsFixed(1)}°',
              subtitle: 'Target ${s.bed.target.toStringAsFixed(0)}° · Tap to set',
              progress: s.bed.power,
              onTap: () => _showTemperatureDialog(
                heater: 'heater_bed',
                title: 'Bed temperature',
                actual: s.bed.actual,
                target: s.bed.target,
                presets: const [0, 50, 60, 70, 90, 105],
                maximum: 130,
              ),
            ),
            MetricTile(
              icon: Icons.layers,
              label: 'Print',
              value: '${(s.progress * 100).toStringAsFixed(1)}%',
              subtitle: s.filename.isEmpty ? 'Tap to choose a file' : s.filename,
              progress: s.progress,
              onTap: _showFileSelector,
            ),
            MetricTile(
              icon: Icons.schedule,
              label: 'Elapsed',
              value: _duration(s.printDuration),
              subtitle: '${s.printState} · Tap for printer totals',
              onTap: _showPrinterTotals,
            ),
          ],
        );
      }),
      const SizedBox(height: 14),
      LayoutBuilder(builder: (context, box) {
        final horizontal = box.maxWidth >= 850;
        final printCard = Expanded(
          flex: 1,
          child: _DashboardPrintCard(client: client, onChooseFile: _showFileSelector),
        );
        final cameraCard = Expanded(
          flex: 1,
          child: DashboardCameraPreview(client: client),
        );
        return horizontal
            ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [printCard, const SizedBox(width: 14), cameraCard])
            : Column(children: [
                SizedBox(width: double.infinity, child: _DashboardPrintCard(client: client, onChooseFile: _showFileSelector)),
                const SizedBox(height: 14),
                SizedBox(width: double.infinity, child: DashboardCameraPreview(client: client)),
              ]);
      }),
      const SizedBox(height: 14),
      SectionCard(child: Wrap(spacing: 10, runSpacing: 10, children: [
        FilledButton.tonalIcon(onPressed: () => client.home('ALL'), icon: const Icon(Icons.home), label: const Text('Home all')),
        FilledButton.tonalIcon(onPressed: () => client.runGcode('BED_MESH_CALIBRATE'), icon: const Icon(Icons.grid_4x4), label: const Text('Bed mesh')),
        FilledButton.tonalIcon(onPressed: () => client.runGcode('Z_TILT_ADJUST'), icon: const Icon(Icons.height), label: const Text('Z tilt')),
        OutlinedButton.icon(onPressed: client.emergencyStop, icon: const Icon(Icons.warning_amber), label: const Text('E-STOP')),
      ])),
    ]);
  }

  Future<void> _showTemperatureDialog({
    required String heater,
    required String title,
    required double actual,
    required double target,
    required List<int> presets,
    required double maximum,
  }) async {
    final controller = TextEditingController(text: target.round().toString());
    double selected = target.clamp(0, maximum).toDouble();
    final result = await showDialog<double>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(title),
          content: SizedBox(
            width: 430,
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('Current ${actual.toStringAsFixed(1)}°C', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: presets.map((value) => ChoiceChip(
                  label: Text(value == 0 ? 'Off' : '$value°C'),
                  selected: selected.round() == value,
                  onSelected: (_) {
                    setDialogState(() => selected = value.toDouble());
                    controller.text = value.toString();
                  },
                )).toList(),
              ),
              const SizedBox(height: 18),
              Slider(
                value: selected,
                min: 0,
                max: maximum,
                divisions: maximum.round(),
                label: '${selected.round()}°C',
                onChanged: (value) {
                  setDialogState(() => selected = value);
                  controller.text = value.round().toString();
                },
              ),
              TextField(
                controller: controller,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Target temperature °C'),
                onChanged: (text) {
                  final value = double.tryParse(text);
                  if (value != null) setDialogState(() => selected = value.clamp(0, maximum).toDouble());
                },
              ),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Cancel')),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, double.tryParse(controller.text)?.clamp(0, maximum).toDouble() ?? selected),
              child: const Text('Set temperature'),
            ),
          ],
        ),
      ),
    );
    controller.dispose();
    if (result != null) await client.setTemperature(heater, result);
  }

  Future<void> _showFileSelector() async {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Row(children: [Icon(Icons.folder_open), SizedBox(width: 10), Text('Choose G-code file')]),
        content: SizedBox(
          width: 820,
          height: 560,
          child: FutureBuilder<List<PrinterFile>>(
            future: client.listGcodeFiles(),
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
              if (snapshot.hasError) return Center(child: Text('Could not load files:\n${snapshot.error}', textAlign: TextAlign.center));
              final files = snapshot.data ?? const [];
              if (files.isEmpty) return const Center(child: Text('No G-code files found. Upload one from the Files page.'));
              return ListView.separated(
                itemCount: files.length,
                separatorBuilder: (_, __) => const Divider(height: 1),
                itemBuilder: (context, index) {
                  final file = files[index];
                  final thumb = client.thumbnailUri(file);
                  return ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                    leading: SizedBox(
                      width: 72,
                      height: 72,
                      child: thumb == null
                          ? const Icon(Icons.insert_drive_file, size: 42)
                          : ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: Image.network(thumb.toString(), fit: BoxFit.contain, errorBuilder: (_, __, ___) => const Icon(Icons.insert_drive_file, size: 42)),
                            ),
                    ),
                    title: Text(file.name, maxLines: 2, overflow: TextOverflow.ellipsis),
                    subtitle: Text('${_fileSize(file.size)}${file.estimatedTime > 0 ? ' · ${_duration(file.estimatedTime)} estimated' : ''}'),
                    trailing: FilledButton.icon(
                      onPressed: () async {
                        final confirmed = await showDialog<bool>(
                          context: dialogContext,
                          builder: (confirmContext) => AlertDialog(
                            title: const Text('Start print?'),
                            content: Text(file.name),
                            actions: [
                              TextButton(onPressed: () => Navigator.pop(confirmContext, false), child: const Text('Cancel')),
                              FilledButton(onPressed: () => Navigator.pop(confirmContext, true), child: const Text('Print')),
                            ],
                          ),
                        ) ?? false;
                        if (!confirmed) return;
                        await client.startPrint(file.path);
                        if (dialogContext.mounted) Navigator.pop(dialogContext);
                      },
                      icon: const Icon(Icons.play_arrow),
                      label: const Text('Print'),
                    ),
                  );
                },
              );
            },
          ),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Close'))],
      ),
    );
  }

  Future<void> _showPrinterTotals() async {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Row(children: [Icon(Icons.query_stats), SizedBox(width: 10), Text('Printer time statistics')]),
        content: SizedBox(
          width: 520,
          child: FutureBuilder<Map<String, dynamic>>(
            future: client.getHistoryTotals(),
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) return const SizedBox(height: 180, child: Center(child: CircularProgressIndicator()));
              if (snapshot.hasError) return Text('Could not load history totals:\n${snapshot.error}');
              final totals = snapshot.data ?? const {};
              return Column(mainAxisSize: MainAxisSize.min, children: [
                _StatRow(label: 'Total jobs', value: _whole(totals['total_jobs'])),
                _StatRow(label: 'Total job time', value: _duration(_number(totals['total_time']))),
                _StatRow(label: 'Total print time', value: _duration(_number(totals['total_print_time']))),
                _StatRow(label: 'Longest job', value: _duration(_number(totals['longest_job']))),
                _StatRow(label: 'Longest print', value: _duration(_number(totals['longest_print']))),
                _StatRow(label: 'Filament used', value: _filament(_number(totals['total_filament_used']))),
                if (totals['completed_jobs'] != null) _StatRow(label: 'Completed', value: _whole(totals['completed_jobs'])),
                if (totals['cancelled_jobs'] != null) _StatRow(label: 'Cancelled', value: _whole(totals['cancelled_jobs'])),
                if (totals['failed_jobs'] != null) _StatRow(label: 'Failed', value: _whole(totals['failed_jobs'])),
              ]);
            },
          ),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Close'))],
      ),
    );
  }
}

class _DashboardPrintCard extends StatelessWidget {
  const _DashboardPrintCard({required this.client, required this.onChooseFile});
  final MoonrakerClient client;
  final VoidCallback onChooseFile;

  @override
  Widget build(BuildContext context) {
    final s = client.state;
    final active = s.filename.isNotEmpty || s.printState == 'printing' || s.printState == 'paused';
    return SectionCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          const Icon(Icons.print_rounded),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              active ? (s.filename.isEmpty ? 'Active print' : s.filename) : 'Print preview',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
            ),
          ),
        ]),
        const SizedBox(height: 8),
        AspectRatio(
          aspectRatio: 16 / 9,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: _CurrentFilePreview(client: client, filename: s.filename),
          ),
        ),
        const SizedBox(height: 10),
        Text(
          active
              ? '${(s.progress * 100).toStringAsFixed(1)}% · ${_duration(s.printDuration)} · ${s.printState}'
              : 'Choose a G-code file to show its full preview here.',
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(height: 8),
        LinearProgressIndicator(value: active ? s.progress : 0),
        const SizedBox(height: 12),
        Wrap(spacing: 8, runSpacing: 8, children: [
          FilledButton.icon(onPressed: onChooseFile, icon: const Icon(Icons.folder_open), label: const Text('Choose file')),
          FilledButton.tonalIcon(onPressed: s.printState == 'printing' ? client.pause : null, icon: const Icon(Icons.pause), label: const Text('Pause')),
          FilledButton.tonalIcon(onPressed: s.printState == 'paused' ? client.resume : null, icon: const Icon(Icons.play_arrow), label: const Text('Resume')),
          OutlinedButton.icon(onPressed: active ? client.cancelPrint : null, icon: const Icon(Icons.cancel), label: const Text('Cancel')),
        ]),
      ]),
    );
  }
}

class _CurrentFilePreview extends StatefulWidget {
  const _CurrentFilePreview({required this.client, required this.filename});
  final MoonrakerClient client;
  final String filename;

  @override
  State<_CurrentFilePreview> createState() => _CurrentFilePreviewState();
}

class _CurrentFilePreviewState extends State<_CurrentFilePreview> {
  Future<Uri?>? preview;

  @override
  void initState() {
    super.initState();
    preview = _load();
  }

  @override
  void didUpdateWidget(covariant _CurrentFilePreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.filename != widget.filename || oldWidget.client != widget.client) {
      final nextPreview = _load();
      setState(() {
        preview = nextPreview;
      });
    }
  }

  Future<Uri?> _load() async {
    if (widget.filename.isEmpty) return null;
    try {
      final metadata = await widget.client.getFileMetadata(widget.filename);
      final thumbnails = metadata['thumbnails'];
      if (thumbnails is! List || thumbnails.isEmpty) return null;
      final candidates = thumbnails.whereType<Map>().toList()
        ..sort((a, b) => _number(b['size']).compareTo(_number(a['size'])));
      if (candidates.isEmpty) return null;
      final relative = candidates.first['relative_path']?.toString();
      if (relative == null || relative.isEmpty) return null;
      final file = PrinterFile(
        path: widget.filename,
        name: widget.filename.split('/').last,
        thumbnailPath: relative,
      );
      return widget.client.thumbnailUri(file);
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) => Card(
    clipBehavior: Clip.antiAlias,
    margin: EdgeInsets.zero,
    child: FutureBuilder<Uri?>(
      future: preview,
      builder: (context, snapshot) {
        final uri = snapshot.data;
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator(strokeWidth: 2));
        }
        if (uri == null) {
          return const Center(child: Icon(Icons.print_rounded, size: 72));
        }
        return Container(
          color: Colors.black26,
          alignment: Alignment.center,
          child: Image.network(
            uri.toString(),
            width: double.infinity,
            height: double.infinity,
            fit: BoxFit.contain,
            errorBuilder: (_, __, ___) => const Center(child: Icon(Icons.print_rounded, size: 72)),
          ),
        );
      },
    ),
  );
}

class _StatRow extends StatelessWidget {
  const _StatRow({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: Row(children: [Expanded(child: Text(label)), Text(value, style: const TextStyle(fontWeight: FontWeight.w800))]),
  );
}

String _whole(dynamic value) => _number(value).round().toString();
double _number(dynamic value) => value is num ? value.toDouble() : double.tryParse('$value') ?? 0;
String _filament(double millimeters) => millimeters >= 1000 ? '${(millimeters / 1000).toStringAsFixed(2)} m' : '${millimeters.toStringAsFixed(0)} mm';

class DashboardCameraPreview extends StatefulWidget {
  const DashboardCameraPreview({super.key, required this.client});
  final MoonrakerClient client;

  @override
  State<DashboardCameraPreview> createState() => _DashboardCameraPreviewState();
}

class _DashboardCameraPreviewState extends State<DashboardCameraPreview> {
  String? url;
  String? error;
  bool loading = true;
  int reloadKey = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant DashboardCameraPreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.client != widget.client) _load();
  }

  Future<void> _load() async {
    setState(() { loading = true; error = null; });
    try {
      final cameras = await widget.client.listWebcams();
      var next = cameras.isNotEmpty ? widget.client.cameraStreamUrl(cameras.first) : null;
      if (next == null || next.isEmpty) {
        final base = widget.client.profile.httpBase;
        next = Uri(scheme: base.scheme, host: base.host, path: '/webcam/', query: 'action=stream').toString();
      }
      if (!mounted) return;
      setState(() { url = next; loading = false; reloadKey++; });
    } catch (e) {
      if (!mounted) return;
      setState(() { loading = false; error = e.toString().replaceFirst('Bad state: ', ''); });
    }
  }

  @override
  Widget build(BuildContext context) {
    return SectionCard(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        const Icon(Icons.videocam), const SizedBox(width: 8),
        Text('Live camera', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
        const Spacer(),
        IconButton(onPressed: _load, icon: const Icon(Icons.refresh), tooltip: 'Reload camera'),
      ]),
      const SizedBox(height: 8),
      AspectRatio(
        aspectRatio: 16 / 9,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: loading
              ? const Center(child: CircularProgressIndicator())
              : error != null
                  ? Center(child: Padding(padding: const EdgeInsets.all(12), child: Text(error!, textAlign: TextAlign.center)))
                  : CameraStreamView(
                      url: url!,
                      reloadKey: reloadKey,
                      fit: BoxFit.cover,
                      errorBuilder: (_, e) => Center(
                        child: Text(
                          'Camera unavailable\n$e',
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ),
        ),
      ),
      const SizedBox(height: 6),
      Text('Live preview from the first configured Moonraker webcam.', style: Theme.of(context).textTheme.bodySmall),
    ]));
  }
}

class PrintPage extends StatelessWidget {
  const PrintPage({super.key, required this.client});
  final MoonrakerClient client;
  @override
  Widget build(BuildContext context) {
    final s = client.state;
    return PageFrame(children: [
      ConnectionBanner(client: client), const SizedBox(height: 14),
      SectionCard(child: Column(children: [
        const Icon(Icons.print_rounded, size: 84), const SizedBox(height: 12),
        Text(s.filename.isEmpty ? 'No active print' : s.filename, style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 16), LinearProgressIndicator(value: s.progress), const SizedBox(height: 8),
        Text('${(s.progress * 100).toStringAsFixed(1)}% · ${_duration(s.printDuration)} · ${s.printState}'),
        const SizedBox(height: 20), Wrap(spacing: 10, children: [
          FilledButton.icon(onPressed: s.printState == 'printing' ? client.pause : null, icon: const Icon(Icons.pause), label: const Text('Pause')),
          FilledButton.icon(onPressed: s.printState == 'paused' ? client.resume : null, icon: const Icon(Icons.play_arrow), label: const Text('Resume')),
          OutlinedButton.icon(onPressed: s.filename.isNotEmpty ? client.cancelPrint : null, icon: const Icon(Icons.cancel), label: const Text('Cancel')),
        ]),
      ])),
    ]);
  }
}

class FilesPage extends StatefulWidget {
  const FilesPage({super.key, required this.client});
  final MoonrakerClient client;
  @override
  State<FilesPage> createState() => _FilesPageState();
}

class _FilesPageState extends State<FilesPage> {
  Future<List<PrinterFile>>? files;
  bool uploading = false;

  @override
  void initState() {
    super.initState();
    files = widget.client.listGcodeFiles();
  }

  void reload() {
    final nextFiles = widget.client.listGcodeFiles();
    setState(() {
      files = nextFiles;
    });
  }

  @override
  Widget build(BuildContext context) => PageFrame(children: [
        Row(children: [
          Text('G-code files', style: Theme.of(context).textTheme.headlineSmall),
          const Spacer(),
          FilledButton.icon(
            onPressed: uploading ? null : _upload,
            icon: uploading
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.upload_file),
            label: Text(uploading ? 'Uploading…' : 'Upload'),
          ),
          const SizedBox(width: 8),
          IconButton(onPressed: reload, icon: const Icon(Icons.refresh), tooltip: 'Refresh'),
        ]),
        const SizedBox(height: 12),
        FutureBuilder<List<PrinterFile>>(
          future: files,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: Padding(padding: EdgeInsets.all(40), child: CircularProgressIndicator()));
            }
            if (snapshot.hasError) return SectionCard(child: Text('Could not load files: ${snapshot.error}'));
            final data = snapshot.data ?? const [];
            if (data.isEmpty) return const SectionCard(child: Text('No G-code files found. Tap Upload to add one.'));
            return LayoutBuilder(builder: (context, box) {
              final columns = box.maxWidth > 1200 ? 4 : box.maxWidth > 800 ? 3 : box.maxWidth > 500 ? 2 : 1;
              return GridView.count(
                crossAxisCount: columns,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                childAspectRatio: 1.35,
                mainAxisSpacing: 12,
                crossAxisSpacing: 12,
                children: data.map(_fileCard).toList(),
              );
            });
          },
        ),
      ]);

  Widget _fileCard(PrinterFile file) {
    final thumb = widget.client.thumbnailUri(file);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Expanded(
          child: thumb == null
              ? const Center(child: Icon(Icons.insert_drive_file, size: 58))
              : Image.network(
                  thumb.toString(),
                  fit: BoxFit.contain,
                  errorBuilder: (_, __, ___) => const Center(child: Icon(Icons.insert_drive_file, size: 58)),
                ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 8, 10),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(file.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 5),
            Text('${_fileSize(file.size)}${file.estimatedTime > 0 ? ' · ${_duration(file.estimatedTime)} est.' : ''}', maxLines: 1),
            Row(children: [
              FilledButton.icon(onPressed: () => _start(file), icon: const Icon(Icons.play_arrow), label: const Text('Print')),
              const Spacer(),
              IconButton(onPressed: () => _delete(file), icon: const Icon(Icons.delete_outline), tooltip: 'Delete'),
            ]),
          ]),
        ),
      ]),
    );
  }

  Future<void> _upload() async {
    setState(() => uploading = true);
    try {
      await widget.client.pickAndUploadGcode();
      reload();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Upload complete')));
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Upload failed: $error')));
    } finally {
      if (mounted) setState(() => uploading = false);
    }
  }

  Future<void> _start(PrinterFile file) async {
    final ok = await showDialog<bool>(
          context: context,
          builder: (_) => AlertDialog(
            title: const Text('Start print?'),
            content: Text(file.name),
            actions: [
              TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
              FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Print')),
            ],
          ),
        ) ??
        false;
    if (ok) await widget.client.startPrint(file.path);
  }

  Future<void> _delete(PrinterFile file) async {
    final ok = await showDialog<bool>(
          context: context,
          builder: (_) => AlertDialog(
            title: const Text('Delete file?'),
            content: Text(file.path),
            actions: [
              TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Keep')),
              FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Delete')),
            ],
          ),
        ) ??
        false;
    if (!ok) return;
    try {
      await widget.client.deleteGcodeFile(file.path);
      reload();
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Delete failed: $error')));
    }
  }
}

class TemperaturesPage extends StatefulWidget {
  const TemperaturesPage({super.key, required this.client});
  final MoonrakerClient client;
  @override State<TemperaturesPage> createState() => _TemperaturesPageState();
}
class _TemperaturesPageState extends State<TemperaturesPage> {
  final hotend = TextEditingController();
  final bed = TextEditingController();
  @override
  Widget build(BuildContext context) {
    final s = widget.client.state;
    return PageFrame(children: [
      ConnectionBanner(client: widget.client), const SizedBox(height: 14),
      _heater(context, 'Hotend', Icons.local_fire_department, s.extruder.actual, s.extruder.target, hotend, 'extruder', [0, 170, 200, 220, 240]),
      const SizedBox(height: 12),
      _heater(context, 'Bed', Icons.grid_on, s.bed.actual, s.bed.target, bed, 'heater_bed', [0, 50, 60, 80, 100]),
    ]);
  }
  Widget _heater(BuildContext context, String title, IconData icon, double actual, double target, TextEditingController controller, String heater, List<int> presets) => SectionCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    Row(children: [Icon(icon), const SizedBox(width: 8), Text(title, style: Theme.of(context).textTheme.titleLarge), const Spacer(), Text('${actual.toStringAsFixed(1)}° / ${target.toStringAsFixed(0)}°', style: Theme.of(context).textTheme.headlineSmall)]),
    const SizedBox(height: 16), LinearProgressIndicator(value: target <= 0 ? 0 : (actual / target).clamp(0, 1)), const SizedBox(height: 16),
    Wrap(spacing: 8, runSpacing: 8, children: presets.map((v) => OutlinedButton(onPressed: () => widget.client.setTemperature(heater, v.toDouble()), child: Text(v == 0 ? 'Off' : '$v°'))).toList()),
    const SizedBox(height: 12), Row(children: [Expanded(child: TextField(controller: controller, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Custom target'))), const SizedBox(width: 10), FilledButton(onPressed: () { final value = double.tryParse(controller.text); if (value != null) widget.client.setTemperature(heater, value); }, child: const Text('Set'))]),
  ]));
}

class FansPage extends StatefulWidget {
  const FansPage({super.key, required this.client});
  final MoonrakerClient client;

  @override
  State<FansPage> createState() => _FansPageState();
}

class _FansPageState extends State<FansPage> {
  final Map<String, double> _pending = <String, double>{};
  final Set<String> _sending = <String>{};

  @override
  Widget build(BuildContext context) {
    final fans = widget.client.state.fans.values.toList()
      ..sort((a, b) => a.displayName.compareTo(b.displayName));

    return PageFrame(children: [
      ConnectionBanner(client: widget.client),
      const SizedBox(height: 14),
      if (fans.isEmpty)
        const SectionCard(
          child: Padding(
            padding: EdgeInsets.symmetric(vertical: 28),
            child: Column(children: [
              Icon(Icons.air_rounded, size: 54),
              SizedBox(height: 12),
              Text('No controllable fans were discovered.'),
              SizedBox(height: 6),
              Text('KeystonesOS detects [fan] and [fan_generic ...] sections.'),
            ]),
          ),
        )
      else
        ...fans.map(_fanCard),
    ]);
  }

  Widget _fanCard(FanReading fan) {
    final live = fan.speed.clamp(0.0, 1.0).toDouble();
    final value = (_pending[fan.objectName] ?? live).clamp(0.0, 1.0).toDouble();
    final percent = (value * 100).round();
    final sending = _sending.contains(fan.objectName);

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: SectionCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Icon(Icons.air_rounded),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(fan.displayName, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                Text(fan.objectName, style: Theme.of(context).textTheme.bodySmall),
              ]),
            ),
            Text('$percent%', style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
          ]),
          if (fan.rpm != null) ...[
            const SizedBox(height: 4),
            Text('${fan.rpm!.round()} RPM'),
          ],
          const SizedBox(height: 12),
          Slider(
            value: value,
            divisions: 20,
            label: '$percent%',
            onChanged: sending ? null : (next) => setState(() => _pending[fan.objectName] = next),
            onChangeEnd: sending ? null : (next) => _send(fan, next),
          ),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final preset in const [0, 25, 50, 75, 100])
              OutlinedButton(
                onPressed: sending ? null : () => _send(fan, preset / 100),
                child: Text(preset == 0 ? 'Off' : '$preset%'),
              ),
          ]),
          if (sending) ...[
            const SizedBox(height: 8),
            const LinearProgressIndicator(),
          ],
        ]),
      ),
    );
  }

  Future<void> _send(FanReading fan, double speed) async {
    setState(() {
      _pending[fan.objectName] = speed;
      _sending.add(fan.objectName);
    });
    try {
      await widget.client.setFanSpeed(fan.objectName, speed);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${fan.displayName} set to ${(speed * 100).round()}%')),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$error')));
      }
    } finally {
      if (mounted) {
        setState(() {
          _pending.remove(fan.objectName);
          _sending.remove(fan.objectName);
        });
      }
    }
  }
}

class MovementPage extends StatefulWidget {
  const MovementPage({super.key, required this.client});
  final MoonrakerClient client;
  @override
  State<MovementPage> createState() => _MovementPageState();
}

class _MovementPageState extends State<MovementPage> {
  double distance = 10;
  int speed = 100;

  @override
  Widget build(BuildContext context) {
    final s = widget.client.state;

    Widget jog(String text, String axis, double sign) => SizedBox(
          width: 88,
          height: 64,
          child: FilledButton.tonal(
            onPressed: () => widget.client.jog(
              axis: axis,
              distance: distance * sign,
              speed: speed,
            ),
            child: Text(text, style: const TextStyle(fontSize: 17)),
          ),
        );

    Widget blank() => const SizedBox(width: 88, height: 64);

    return PageFrame(children: [
      SectionCard(
        child: Column(children: [
          Text(
            'X ${s.position[0].toStringAsFixed(2)}   '
            'Y ${s.position[1].toStringAsFixed(2)}   '
            'Z ${s.position[2].toStringAsFixed(2)}',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          Text('Homed: ${s.homedAxes.isEmpty ? 'none' : s.homedAxes.toUpperCase()}'),
          const SizedBox(height: 22),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [blank(), const SizedBox(width: 10), jog('Y+', 'Y', 1), const SizedBox(width: 10), blank()],
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              jog('X−', 'X', -1),
              const SizedBox(width: 10),
              SizedBox(
                width: 88,
                height: 64,
                child: FilledButton(
                  onPressed: () => widget.client.home('ALL'),
                  child: const Icon(Icons.home, size: 28),
                ),
              ),
              const SizedBox(width: 10),
              jog('X+', 'X', 1),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [blank(), const SizedBox(width: 10), jog('Y−', 'Y', -1), const SizedBox(width: 10), blank()],
          ),
          const SizedBox(height: 20),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [jog('Z−', 'Z', -1), const SizedBox(width: 14), jog('Z+', 'Z', 1)],
          ),
        ]),
      ),
      const SizedBox(height: 12),
      SectionCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Jog distance'),
          SegmentedButton<double>(
            segments: const [
              ButtonSegment(value: .1, label: Text('0.1')),
              ButtonSegment(value: 1, label: Text('1')),
              ButtonSegment(value: 10, label: Text('10')),
              ButtonSegment(value: 50, label: Text('50')),
            ],
            selected: {distance},
            onSelectionChanged: (v) => setState(() => distance = v.first),
          ),
          const SizedBox(height: 14),
          Text('Speed: $speed mm/s'),
          Slider(
            value: speed.toDouble(),
            min: 10,
            max: 300,
            divisions: 29,
            onChanged: (v) => setState(() => speed = v.round()),
          ),
          Wrap(spacing: 8, runSpacing: 8, children: [
            OutlinedButton(onPressed: () => widget.client.home('X'), child: const Text('Home X')),
            OutlinedButton(onPressed: () => widget.client.home('Y'), child: const Text('Home Y')),
            OutlinedButton(onPressed: () => widget.client.home('Z'), child: const Text('Home Z')),
            OutlinedButton(onPressed: widget.client.motorsOff, child: const Text('Motors off')),
          ]),
        ]),
      ),
    ]);
  }
}

class FilamentPage extends StatelessWidget {
  const FilamentPage({super.key, required this.client});
  final MoonrakerClient client;
  @override Widget build(BuildContext context) => PageFrame(children: [
    SectionCard(child: Column(children: [
      const Icon(Icons.view_in_ar, size: 64), const SizedBox(height: 12), Text('Filament controls', style: Theme.of(context).textTheme.headlineSmall), const SizedBox(height: 16),
      Wrap(spacing: 10, runSpacing: 10, children: [
        FilledButton.icon(onPressed: () => client.runGcode('M83\nG1 E10 F300'), icon: const Icon(Icons.arrow_forward), label: const Text('Extrude 10 mm')),
        FilledButton.tonalIcon(onPressed: () => client.runGcode('M83\nG1 E-10 F300'), icon: const Icon(Icons.arrow_back), label: const Text('Retract 10 mm')),
        OutlinedButton(onPressed: () => client.runGcode('LOAD_FILAMENT'), child: const Text('LOAD_FILAMENT')),
        OutlinedButton(onPressed: () => client.runGcode('UNLOAD_FILAMENT'), child: const Text('UNLOAD_FILAMENT')),
      ]),
    ])),
  ]);
}

class CalibrationPage extends StatefulWidget {
  const CalibrationPage({super.key, required this.client});
  final MoonrakerClient client;
  @override
  State<CalibrationPage> createState() => _CalibrationPageState();
}

class _CalibrationPageState extends State<CalibrationPage> {
  bool screwsRunning = false;

  @override
  Widget build(BuildContext context) {
    final mesh = widget.client.state.bedMesh;
    final actions = <(String, String, VoidCallback, IconData)>[
      ('Calibrate bed mesh', 'Measures the bed surface so Klipper can compensate for small height differences.', () => widget.client.runGcode('BED_MESH_CALIBRATE'), Icons.grid_4x4),
      ('Screws tilt adjust', 'Probes each bed screw and tells you how far and which direction to turn it.', _runScrewsTilt, Icons.build_circle),
      ('Z tilt', 'Automatically levels a gantry driven by two or more independent Z motors.', () => widget.client.runGcode('Z_TILT_ADJUST'), Icons.height),
      ('Quad gantry', 'Automatically levels a four-motor Z gantry, commonly used on larger CoreXY printers.', () => widget.client.runGcode('QUAD_GANTRY_LEVEL'), Icons.align_vertical_center),
      ('Probe accuracy', 'Repeats probe measurements to check consistency and measurement spread.', () => widget.client.runGcode('PROBE_ACCURACY'), Icons.gps_fixed),
      ('PID hotend', 'Tunes hotend heater control for steadier temperatures and less overshoot.', () => widget.client.runGcode('PID_CALIBRATE HEATER=extruder TARGET=220'), Icons.local_fire_department),
    ];
    return PageFrame(children: [
      Text('Calibration', style: Theme.of(context).textTheme.headlineSmall),
      const SizedBox(height: 12),
      LayoutBuilder(
        builder: (context, box) => GridView.count(
          crossAxisCount: box.maxWidth > 900 ? 3 : box.maxWidth > 550 ? 2 : 1,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          childAspectRatio: 2.6,
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          children: actions
              .map((a) => Card(
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: a.$3,
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Row(children: [
                          Icon(a.$4, size: 34),
                          const SizedBox(width: 14),
                          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
                            Text(a.$1, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                            const SizedBox(height: 5),
                            Text(a.$2, maxLines: 3, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.bodySmall),
                          ])),
                          const SizedBox(width: 8),
                          const Icon(Icons.play_arrow_rounded),
                        ]),
                      ),
                    ),
                  ))
              .toList(),
        ),
      ),
      const SizedBox(height: 16),
      Row(children: [
        Text('Bed mesh', style: Theme.of(context).textTheme.headlineSmall),
        const Spacer(),
        OutlinedButton.icon(onPressed: () => widget.client.runGcode('BED_MESH_PROFILE LOAD=default'), icon: const Icon(Icons.download), label: const Text('Load default')),
        const SizedBox(width: 8),
        FilledButton.tonalIcon(onPressed: () => widget.client.runGcode('BED_MESH_CALIBRATE'), icon: const Icon(Icons.refresh), label: const Text('Calibrate')),
      ]),
      const SizedBox(height: 10),
      SectionCard(
        child: mesh.hasMesh
            ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(mesh.profileName.isEmpty ? 'Current mesh' : 'Profile: ${mesh.profileName}', style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 4),
                Text('${mesh.matrix.first.length} × ${mesh.matrix.length} points · X ${mesh.meshMin[0].toStringAsFixed(0)}–${mesh.meshMax[0].toStringAsFixed(0)} · Y ${mesh.meshMin[1].toStringAsFixed(0)}–${mesh.meshMax[1].toStringAsFixed(0)}'),
                const SizedBox(height: 12),
                const SizedBox(height: 12),
                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1000),
                    child: AspectRatio(
                      aspectRatio: math.max(
                        0.5,
                        (mesh.meshMax[0] - mesh.meshMin[0]).abs() /
                            math.max(1, (mesh.meshMax[1] - mesh.meshMin[1]).abs()),
                      ),
                      child: BedMeshView(mesh: mesh),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                BedMeshLegend(mesh: mesh),
              ])
            : const SizedBox(height: 180, child: Center(child: Text('No active bed mesh. Load a profile or run BED_MESH_CALIBRATE.'))),
      ),
    ]);
  }

  Future<void> _runScrewsTilt() async {
    if (screwsRunning) return;
    setState(() => screwsRunning = true);
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => ScrewsTiltDialog(client: widget.client),
    );
    if (mounted) setState(() => screwsRunning = false);
  }
}

class ScrewsTiltDialog extends StatefulWidget {
  const ScrewsTiltDialog({super.key, required this.client});
  final MoonrakerClient client;

  @override
  State<ScrewsTiltDialog> createState() => _ScrewsTiltDialogState();
}

class _ScrewsTiltDialogState extends State<ScrewsTiltDialog> {
  Timer? timer;
  late List<ScrewTiltResult> baseline;
  bool running = true;
  String? error;

  @override
  void initState() {
    super.initState();
    baseline = List<ScrewTiltResult>.from(widget.client.state.screwResults);
    timer = Timer.periodic(const Duration(milliseconds: 350), (_) {
      if (mounted) setState(() {});
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _run());
  }

  Future<void> _run() async {
    if (!mounted) return;
    final homed = widget.client.state.homedAxes.toLowerCase();
    if (!(homed.contains('x') && homed.contains('y') && homed.contains('z'))) {
      setState(() {
        running = false;
        error = 'The printer must be homed before running Screws Tilt Adjust.';
      });
      return;
    }
    setState(() {
      running = true;
      error = null;
      baseline = List<ScrewTiltResult>.from(widget.client.state.screwResults);
    });
    try {
      await widget.client.runGcode(
        'SCREWS_TILT_CALCULATE',
        timeout: const Duration(minutes: 10),
      );
    } catch (e) {
      if (mounted) {
        setState(() {
          error = e.toString().replaceFirst('Bad state: ', '');
        });
      }
    } finally {
      if (mounted) setState(() => running = false);
    }
  }

  Future<void> _homeAndRetry() async {
    if (!mounted) return;
    setState(() {
      running = true;
      error = null;
    });
    try {
      await widget.client.home('ALL');
      await _run();
    } catch (e) {
      if (mounted) {
        setState(() {
          running = false;
          error = 'Homing failed: ${e.toString().replaceFirst('Bad state: ', '')}';
        });
      }
    }
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final results = widget.client.state.screwResults;
    final ready = results.isNotEmpty && !_sameResults(results, baseline);

    return AlertDialog(
      title: const Row(
        children: [
          Icon(Icons.build),
          SizedBox(width: 10),
          Text('Screws tilt adjust'),
        ],
      ),
      content: SizedBox(
        width: 540,
        child: error != null
            ? Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.error_outline, size: 42),
                    const SizedBox(height: 12),
                    Text(error!, textAlign: TextAlign.center),
                  ],
                ),
              )
            : ready
                ? ListView.separated(
                    shrinkWrap: true,
                    itemCount: results.length,
                    separatorBuilder: (_, __) => const Divider(),
                    itemBuilder: (_, i) {
                      final r = results[i];
                      return ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          _screwLabel(results, i),
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        trailing: r.isBase
                            ? const Chip(label: Text('Base'))
                            : Chip(
                                avatar: Icon(
                                  r.sign.toUpperCase() == 'CW'
                                      ? Icons.rotate_right
                                      : Icons.rotate_left,
                                  size: 18,
                                ),
                                label: Text('${r.sign} ${r.adjust}'),
                              ),
                      );
                    },
                  )
                : const Padding(
                    padding: EdgeInsets.all(32),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        CircularProgressIndicator(),
                        SizedBox(height: 16),
                        Text('Homing and probing screw locations…'),
                        SizedBox(height: 6),
                        Text(
                          'This can take several minutes.',
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('CLOSE'),
        ),
        if (error != null)
          FilledButton.tonalIcon(
            onPressed: running ? null : _homeAndRetry,
            icon: const Icon(Icons.home),
            label: const Text('HOME & RETRY'),
          )
        else
          TextButton(
            onPressed: running ? null : _run,
            child: const Text('RETRY'),
          ),
        FilledButton(
          onPressed: ready ? () => Navigator.pop(context) : null,
          child: const Text('ACCEPT'),
        ),
      ],
    );
  }

  String _screwLabel(List<ScrewTiltResult> results, int index) {
    final result = results[index];
    final hasUsefulCoordinates = results.any((item) => item.x != 0 || item.y != 0);
    if (hasUsefulCoordinates) {
      final minX = results.map((item) => item.x).reduce(math.min);
      final maxX = results.map((item) => item.x).reduce(math.max);
      final minY = results.map((item) => item.y).reduce(math.min);
      final maxY = results.map((item) => item.y).reduce(math.max);
      final horizontal = (result.x - minX).abs() <= (result.x - maxX).abs() ? 'Left' : 'Right';
      final vertical = (result.y - minY).abs() <= (result.y - maxY).abs() ? 'Front' : 'Rear';
      return '$vertical $horizontal';
    }

    // Klipper preserves the screw order from printer.cfg. The common four-screw
    // order is front-left, front-right, rear-right, rear-left.
    const fallback = ['Front Left', 'Front Right', 'Rear Right', 'Rear Left'];
    if (index < fallback.length) return fallback[index];
    return result.name.replaceAll('_', ' ');
  }

  bool _sameResults(List<ScrewTiltResult> a, List<ScrewTiltResult> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i].name != b[i].name ||
          a[i].adjust != b[i].adjust ||
          a[i].z != b[i].z) {
        return false;
      }
    }
    return true;
  }
}

class BedMeshView extends StatelessWidget {
  const BedMeshView({super.key, required this.mesh});
  final BedMeshState mesh;
  @override
  Widget build(BuildContext context) => CustomPaint(
        painter: BedMeshPainter(mesh: mesh, textColor: Theme.of(context).colorScheme.onSurface),
        child: const SizedBox.expand(),
      );
}

class BedMeshPainter extends CustomPainter {
  BedMeshPainter({required this.mesh, required this.textColor});
  final BedMeshState mesh;
  final Color textColor;

  @override
  void paint(Canvas canvas, Size size) {
    final rows = mesh.matrix.length;
    final cols = rows == 0 ? 0 : mesh.matrix.first.length;
    if (rows == 0 || cols == 0) return;

    final values = mesh.matrix.expand((row) => row).toList();
    final minZ = values.reduce(math.min);
    final maxZ = values.reduce(math.max);
    final span = math.max(0.001, maxZ - minZ);

    const leftPad = 66.0;
    const topPad = 24.0;
    const rightPad = 24.0;
    const bottomPad = 62.0;
    final rect = Rect.fromLTWH(
      leftPad,
      topPad,
      math.max(1, size.width - leftPad - rightPad),
      math.max(1, size.height - topPad - bottomPad),
    );
    final cellW = rect.width / cols;
    final cellH = rect.height / rows;
    final paint = Paint();
    final textPainter = TextPainter(textDirection: TextDirection.ltr);

    for (var row = 0; row < rows; row++) {
      for (var col = 0; col < cols; col++) {
        final z = mesh.matrix[rows - 1 - row][col];
        final scale = math.max(0.001, math.max(minZ.abs(), maxZ.abs()));
        final normalized = (z / scale).clamp(-1.0, 1.0);
        paint.color = normalized < 0
            ? Color.lerp(const Color(0xfff0e9d2), const Color(0xff2457d6), -normalized)!
            : Color.lerp(const Color(0xfff0e9d2), const Color(0xfff04444), normalized)!;
        canvas.drawRect(
          Rect.fromLTWH(
            rect.left + col * cellW,
            rect.top + row * cellH,
            cellW + .5,
            cellH + .5,
          ),
          paint,
        );
      }
    }

    paint
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = textColor.withValues(alpha: .7);
    canvas.drawRect(rect, paint);

    void label(String text, Offset offset, {TextAlign align = TextAlign.left, double maxWidth = 180}) {
      textPainter
        ..textAlign = align
        ..text = TextSpan(text: text, style: TextStyle(color: textColor, fontSize: 12))
        ..layout(maxWidth: maxWidth);
      textPainter.paint(canvas, offset);
    }

    final minX = mesh.meshMin[0];
    final maxX = mesh.meshMax[0];
    final minY = mesh.meshMin[1];
    final maxY = mesh.meshMax[1];

    label(minX.toStringAsFixed(0), Offset(rect.left, rect.bottom + 8));
    label(maxX.toStringAsFixed(0), Offset(rect.right - 32, rect.bottom + 8));
    label('X axis →', Offset(rect.center.dx - 26, rect.bottom + 30));

    label(maxY.toStringAsFixed(0), Offset(12, rect.top - 6));
    label(minY.toStringAsFixed(0), Offset(12, rect.bottom - 14));

    canvas.save();
    canvas.translate(18, rect.center.dy + 24);
    canvas.rotate(-math.pi / 2);
    label('Y axis →', Offset.zero);
    canvas.restore();

    label('Low ${minZ.toStringAsFixed(3)} mm', Offset(rect.left, 2));
    final highText = 'High ${maxZ.toStringAsFixed(3)} mm';
    textPainter
      ..text = TextSpan(text: highText, style: TextStyle(color: textColor, fontSize: 12))
      ..layout();
    textPainter.paint(canvas, Offset(rect.right - textPainter.width, 2));
  }

  @override
  bool shouldRepaint(covariant BedMeshPainter oldDelegate) =>
      oldDelegate.mesh != mesh || oldDelegate.textColor != textColor;
}


class BedMeshLegend extends StatelessWidget {
  const BedMeshLegend({super.key, required this.mesh});
  final BedMeshState mesh;

  @override
  Widget build(BuildContext context) {
    final values = mesh.matrix.expand((row) => row).toList();
    final minZ = values.reduce(math.min);
    final maxZ = values.reduce(math.max);
    final range = maxZ - minZ;
    final scheme = Theme.of(context).colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text('${minZ.toStringAsFixed(3)} mm low'),
            const SizedBox(width: 10),
            Expanded(
              child: Container(
                height: 18,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(9),
                  border: Border.all(color: scheme.outlineVariant),
                  gradient: const LinearGradient(
                    colors: [
                      Color(0xff2457d6),
                      Color(0xfff0e9d2),
                      Color(0xfff04444),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Text('${maxZ.toStringAsFixed(3)} mm high'),
          ],
        ),
        const SizedBox(height: 7),
        Text(
          'Blue areas are below the mesh zero plane, cream is near 0.000 mm, '
          'and red areas are above it. Total measured variation: ${range.toStringAsFixed(3)} mm.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    );
  }
}


class CameraPage extends StatefulWidget {
  const CameraPage({super.key, required this.client});
  final MoonrakerClient client;

  @override
  State<CameraPage> createState() => _CameraPageState();
}

class _CameraPageState extends State<CameraPage> {
  final TextEditingController _urlController = TextEditingController();
  List<Map<String, dynamic>> _cameras = const [];
  int _selected = 0;
  bool _loading = true;
  String? _error;
  int _reloadKey = 0;

  @override
  void initState() {
    super.initState();
    _discover();
  }

  @override
  void didUpdateWidget(covariant CameraPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.client != widget.client) _discover();
  }

  @override
  void dispose() {
    _urlController.dispose();
    super.dispose();
  }

  Future<void> _discover() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final cameras = await widget.client.listWebcams();
      if (!mounted) return;
      setState(() {
        _cameras = cameras;
        _selected = 0;
        _loading = false;
        if (cameras.isNotEmpty) {
          _urlController.text = widget.client.cameraStreamUrl(cameras.first) ?? '';
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.toString().replaceFirst('Bad state: ', '');
      });
    }
  }

  void _selectCamera(int? value) {
    if (value == null || value < 0 || value >= _cameras.length) return;
    setState(() {
      _selected = value;
      _urlController.text = widget.client.cameraStreamUrl(_cameras[value]) ?? '';
      _reloadKey++;
    });
  }

  @override
  Widget build(BuildContext context) {
    final url = _urlController.text.trim();
    return PageFrame(children: [
      Row(children: [
        Text('Camera', style: Theme.of(context).textTheme.headlineSmall),
        const Spacer(),
        IconButton(onPressed: _discover, icon: const Icon(Icons.refresh), tooltip: 'Rediscover cameras'),
      ]),
      const SizedBox(height: 12),
      SectionCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (_loading) const LinearProgressIndicator(),
        if (_cameras.isNotEmpty) ...[
          DropdownButtonFormField<int>(
            value: _selected,
            decoration: const InputDecoration(labelText: 'Moonraker camera'),
            items: List.generate(_cameras.length, (i) {
              final camera = _cameras[i];
              return DropdownMenuItem(value: i, child: Text(camera['name']?.toString() ?? 'Camera ${i + 1}'));
            }),
            onChanged: _selectCamera,
          ),
          const SizedBox(height: 12),
        ],
        TextField(
          controller: _urlController,
          decoration: const InputDecoration(
            labelText: 'Camera stream URL',
            hintText: 'http://printer-ip/webcam/?action=stream',
          ),
          onSubmitted: (_) => setState(() => _reloadKey++),
        ),
        const SizedBox(height: 12),
        Wrap(spacing: 10, runSpacing: 10, children: [
          FilledButton.icon(
            onPressed: url.isEmpty ? null : () => setState(() => _reloadKey++),
            icon: const Icon(Icons.play_arrow),
            label: const Text('Load stream'),
          ),
          OutlinedButton.icon(
            onPressed: () {
              final base = widget.client.profile.httpBase;
              final hostOnly = Uri(scheme: base.scheme, host: base.host, path: '/');
              setState(() {
                _urlController.text = hostOnly.resolve('webcam/?action=stream').toString();
                _reloadKey++;
              });
            },
            icon: const Icon(Icons.auto_fix_high),
            label: const Text('Try common URL'),
          ),
        ]),
        if (_error != null) ...[
          const SizedBox(height: 10),
          Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
        ],
      ])),
      const SizedBox(height: 14),
      SectionCard(
        child: AspectRatio(
          aspectRatio: 16 / 9,
          child: url.isEmpty
              ? const Center(child: Text('No camera stream URL configured.'))
              : ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: CameraStreamView(
                    url: url,
                    reloadKey: _reloadKey,
                    fit: BoxFit.contain,
                    errorBuilder: (context, error) => Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(mainAxisSize: MainAxisSize.min, children: [
                          const Icon(Icons.videocam_off, size: 52),
                          const SizedBox(height: 12),
                          Text(
                            'Camera stream could not be loaded.\n$error\n\n'
                            'The URL works in a browser tab, but an embedded Flutter image can be blocked by CORS. '
                            'KeystonesOS now uses a native browser <img> element for web MJPEG streams.',
                            textAlign: TextAlign.center,
                          ),
                        ]),
                      ),
                    ),
                  ),
                ),
        ),
      ),
    ]);
  }
}

class ConsolePage extends StatefulWidget {
  const ConsolePage({super.key, required this.client});
  final MoonrakerClient client;
  @override State<ConsolePage> createState() => _ConsolePageState();
}
class _ConsolePageState extends State<ConsolePage> {
  final command = TextEditingController();
  Timer? timer;
  @override void initState() { super.initState(); timer = Timer.periodic(const Duration(milliseconds: 700), (_) { if (mounted) setState(() {}); }); }
  @override void dispose() { timer?.cancel(); command.dispose(); super.dispose(); }
  @override Widget build(BuildContext context) => Padding(padding: const EdgeInsets.all(18), child: Column(children: [
    Expanded(child: SectionCard(child: ListView(children: widget.client.consoleLines.reversed.take(300).map((line) => SelectableText(line, style: const TextStyle(fontFamily: 'monospace'))).toList()))),
    const SizedBox(height: 10), Row(children: [Expanded(child: TextField(controller: command, decoration: const InputDecoration(labelText: 'G-code command'), onSubmitted: (_) => send())), const SizedBox(width: 10), FilledButton.icon(onPressed: send, icon: const Icon(Icons.send), label: const Text('Send'))]),
  ]));
  Future<void> send() async { final text = command.text.trim(); if (text.isEmpty) return; command.clear(); await widget.client.runGcode(text); }
}

class MacrosPage extends StatelessWidget {
  const MacrosPage({super.key, required this.client});
  final MoonrakerClient client;
  @override Widget build(BuildContext context) {
    const macros = ['PRINT_START', 'PRINT_END', 'CANCEL_PRINT', 'PAUSE', 'RESUME', 'BED_MESH_CALIBRATE', 'G28'];
    return PageFrame(children: [Text('Quick macros', style: Theme.of(context).textTheme.headlineSmall), const SizedBox(height: 12), Wrap(spacing: 10, runSpacing: 10, children: macros.map((m) => FilledButton.tonalIcon(onPressed: () => client.runGcode(m), icon: const Icon(Icons.bolt), label: Text(m))).toList()), const SizedBox(height: 18), const SectionCard(child: Text('Automatic discovery of configured gcode_macro objects is planned for the next build.'))]);
  }
}

class AboutPage extends StatelessWidget {
  const AboutPage({super.key});

  @override
  Widget build(BuildContext context) => PageFrame(children: [
    Center(
      child: Column(children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(32),
          child: Image.asset('assets/branding/keystonesos_icon.png', width: 190, height: 190),
        ),
        const SizedBox(height: 18),
        Text('KeystonesOS', style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w800)),
        const SizedBox(height: 4),
        Text('Foundation release • Version 1.0.0', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        const Text('A responsive Klipper and Moonraker control platform built around your printers.'),
      ]),
    ),
    const SizedBox(height: 18),
    const SectionCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Foundation features', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
      SizedBox(height: 10),
      ListTile(contentPadding: EdgeInsets.zero, leading: Icon(Icons.devices_rounded), title: Text('Phone, tablet and web layouts')),
      ListTile(contentPadding: EdgeInsets.zero, leading: Icon(Icons.videocam_rounded), title: Text('Native Android and web MJPEG camera support')),
      ListTile(contentPadding: EdgeInsets.zero, leading: Icon(Icons.print_rounded), title: Text('Printing, files, movement, temperatures and fans')),
      ListTile(contentPadding: EdgeInsets.zero, leading: Icon(Icons.tune_rounded), title: Text('Calibration, mesh, screws, console and macros')),
      ListTile(contentPadding: EdgeInsets.zero, leading: Icon(Icons.hub_rounded), title: Text('Multiple Moonraker printer profiles')),
    ])),
  ]);
}

class SettingsPage extends StatelessWidget {
  const SettingsPage({
    super.key,
    required this.manager,
    required this.client,
    required this.themeController,
  });

  final PrinterManager manager;
  final MoonrakerClient client;
  final ThemeController themeController;

  @override
  Widget build(BuildContext context) => PageFrame(children: [
    ConnectionBanner(client: client),
    const SizedBox(height: 12),
    SectionCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Display appearance', style: Theme.of(context).textTheme.titleLarge),
      const SizedBox(height: 8),
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: CircleAvatar(backgroundColor: themeController.accentColor),
        title: const Text('Accent color'),
        subtitle: Text('Buttons, selections and highlights • ${_colorHex(themeController.accentColor)}'),
        trailing: const Icon(Icons.color_lens_outlined),
        onTap: () => _pickColor(context, accent: true),
      ),
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: CircleAvatar(
          backgroundColor: themeController.backgroundColor,
          child: const Icon(Icons.dark_mode_outlined),
        ),
        title: const Text('Background color'),
        subtitle: Text('Main display and automatically matched panels • ${_colorHex(themeController.backgroundColor)}'),
        trailing: const Icon(Icons.format_color_fill_outlined),
        onTap: () => _pickColor(context, accent: false),
      ),
      Wrap(spacing: 10, runSpacing: 10, children: [
        FilledButton.tonalIcon(
          onPressed: () => _pickColor(context, accent: true),
          icon: const Icon(Icons.palette_outlined),
          label: const Text('Accent wheel'),
        ),
        FilledButton.tonalIcon(
          onPressed: () => _pickColor(context, accent: false),
          icon: const Icon(Icons.format_color_fill_outlined),
          label: const Text('Background wheel'),
        ),
        OutlinedButton.icon(
          onPressed: () async {
            await themeController.resetAccentColor();
            await themeController.resetBackgroundColor();
          },
          icon: const Icon(Icons.restart_alt),
          label: const Text('Reset display colors'),
        ),
      ]),
    ])),
    const SizedBox(height: 12),
    SectionCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Printer settings', style: Theme.of(context).textTheme.titleLarge),
      const SizedBox(height: 12),
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.link),
        title: Text(client.profile.baseUrl),
        subtitle: Text('${client.state.availableObjects.length} Klipper objects discovered'),
      ),
      Wrap(spacing: 10, runSpacing: 10, children: [
        OutlinedButton.icon(onPressed: client.firmwareRestart, icon: const Icon(Icons.restart_alt), label: const Text('Firmware restart')),
        FilledButton.icon(
          style: FilledButton.styleFrom(backgroundColor: KeystonesTheme.danger),
          onPressed: () => _estop(context),
          icon: const Icon(Icons.warning),
          label: const Text('Emergency stop'),
        ),
        OutlinedButton.icon(onPressed: () => manager.removePrinter(client.profile.id), icon: const Icon(Icons.delete), label: const Text('Remove printer')),
      ]),
    ])),
  ]);

  Future<void> _pickColor(BuildContext context, {required bool accent}) async {
    final selected = await showDialog<Color>(
      context: context,
      builder: (_) => _ColorPickerDialog(
        title: accent ? 'Accent color' : 'Background color',
        initialColor: accent ? themeController.accentColor : themeController.backgroundColor,
        backgroundMode: !accent,
      ),
    );
    if (selected == null) return;
    if (accent) {
      await themeController.setAccentColor(selected);
    } else {
      await themeController.setBackgroundColor(selected);
    }
  }

  Future<void> _estop(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Emergency stop?'),
        content: const Text('This immediately shuts down Klipper.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Back')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('E-STOP')),
        ],
      ),
    ) ?? false;
    if (ok) await client.emergencyStop();
  }
}

class _ColorPickerDialog extends StatefulWidget {
  const _ColorPickerDialog({
    required this.title,
    required this.initialColor,
    required this.backgroundMode,
  });

  final String title;
  final Color initialColor;
  final bool backgroundMode;

  @override
  State<_ColorPickerDialog> createState() => _ColorPickerDialogState();
}

class _ColorPickerDialogState extends State<_ColorPickerDialog> {
  late HSVColor hsv;
  late final TextEditingController hexController;

  static const accentPresets = [
    Color(0xFF168BFF), Color(0xFF3F8CFF), Color(0xFF00AFA0),
    Color(0xFF4CAF50), Color(0xFFFFA726), Color(0xFFEF5350),
    Color(0xFFEC407A), Color(0xFFAB47BC), Color(0xFFB0BEC5),
  ];

  static const backgroundPresets = [
    Color(0xFF0B111A), Color(0xFF0B1018), Color(0xFF071718),
    Color(0xFF101810), Color(0xFF1A120A), Color(0xFF1B0E10),
    Color(0xFF170D19), Color(0xFF181818), Color(0xFF20242A),
  ];

  @override
  void initState() {
    super.initState();
    hsv = HSVColor.fromColor(widget.initialColor);
    hexController = TextEditingController(text: _colorHex(widget.initialColor).replaceFirst('#', ''));
  }

  @override
  void dispose() {
    hexController.dispose();
    super.dispose();
  }

  Color get color => hsv.toColor();

  void _setColor(Color next) {
    setState(() {
      hsv = HSVColor.fromColor(next);
      hexController.text = _colorHex(next).replaceFirst('#', '');
    });
  }

  void _updateHsv(HSVColor next) {
    setState(() {
      hsv = next;
      hexController.text = _colorHex(next.toColor()).replaceFirst('#', '');
    });
  }

  void _applyHex() {
    var value = hexController.text.trim().replaceAll('#', '');
    if (value.length == 6) value = 'FF$value';
    final parsed = int.tryParse(value, radix: 16);
    if (parsed != null && value.length == 8) _setColor(Color(parsed));
  }

  @override
  Widget build(BuildContext context) {
    final presets = widget.backgroundMode ? backgroundPresets : accentPresets;
    return AlertDialog(
      title: Row(children: [const Icon(Icons.palette_outlined), const SizedBox(width: 10), Text(widget.title)]),
      content: SizedBox(
        width: 560,
        child: SingleChildScrollView(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
            Container(
              height: 82,
              decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(14)),
              alignment: Alignment.center,
              child: Text(
                widget.backgroundMode ? 'Display background' : 'KeystonesOS accent',
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  color: color.computeLuminance() > .45 ? Colors.black : Colors.white,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            const SizedBox(height: 16),
            Center(
              child: _HsvColorWheel(
                hsv: hsv,
                size: 250,
                onChanged: (next) => _updateHsv(next.withValue(hsv.value)),
              ),
            ),
            const SizedBox(height: 8),
            const Text('Drag around the color wheel to choose hue and saturation.', textAlign: TextAlign.center),
            const SizedBox(height: 16),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: presets.map((preset) => InkWell(
                onTap: () => _setColor(preset),
                borderRadius: BorderRadius.circular(28),
                child: Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    color: preset,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: preset.toARGB32() == color.toARGB32() ? Colors.white : Colors.white24,
                      width: preset.toARGB32() == color.toARGB32() ? 3 : 1,
                    ),
                  ),
                  child: preset.toARGB32() == color.toARGB32() ? const Icon(Icons.check, color: Colors.white) : null,
                ),
              )).toList(),
            ),
            const SizedBox(height: 18),
            Text('Brightness ${(hsv.value * 100).round()}%'),
            Slider(
              min: widget.backgroundMode ? .02 : .15,
              max: widget.backgroundMode ? .60 : 1,
              value: hsv.value.clamp(widget.backgroundMode ? .02 : .15, widget.backgroundMode ? .60 : 1),
              onChanged: (value) => _updateHsv(hsv.withValue(value)),
            ),
            if (widget.backgroundMode)
              const Text('Darker background colors provide the best text contrast.', textAlign: TextAlign.center),
            const SizedBox(height: 8),
            TextField(
              controller: hexController,
              decoration: InputDecoration(
                labelText: 'Hex color',
                prefixText: '#',
                suffixIcon: IconButton(onPressed: _applyHex, icon: const Icon(Icons.check)),
              ),
              maxLength: 8,
              onSubmitted: (_) => _applyHex(),
            ),
          ]),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(context, color), child: const Text('Apply')),
      ],
    );
  }
}

class _HsvColorWheel extends StatelessWidget {
  const _HsvColorWheel({
    required this.hsv,
    required this.size,
    required this.onChanged,
  });

  final HSVColor hsv;
  final double size;
  final ValueChanged<HSVColor> onChanged;

  void _handle(Offset localPosition) {
    final center = Offset(size / 2, size / 2);
    final delta = localPosition - center;
    final radius = size / 2;
    final distance = delta.distance.clamp(0.0, radius);
    var hue = (math.atan2(delta.dy, delta.dx) * 180 / math.pi + 360) % 360;
    if (distance == 0) hue = hsv.hue;
    onChanged(HSVColor.fromAHSV(1, hue, distance / radius, hsv.value));
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
    onPanStart: (details) => _handle(details.localPosition),
    onPanUpdate: (details) => _handle(details.localPosition),
    onTapDown: (details) => _handle(details.localPosition),
    child: CustomPaint(
      size: Size.square(size),
      painter: _HsvWheelPainter(hsv),
    ),
  );
}

class _HsvWheelPainter extends CustomPainter {
  const _HsvWheelPainter(this.hsv);
  final HSVColor hsv;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.shortestSide / 2;
    const step = 3.0;
    final paint = Paint();

    for (double y = 0; y < size.height; y += step) {
      for (double x = 0; x < size.width; x += step) {
        final delta = Offset(x + step / 2, y + step / 2) - center;
        final distance = delta.distance;
        if (distance > radius) continue;
        final hue = (math.atan2(delta.dy, delta.dx) * 180 / math.pi + 360) % 360;
        final saturation = (distance / radius).clamp(0.0, 1.0);
        paint.color = HSVColor.fromAHSV(1, hue, saturation, hsv.value).toColor();
        canvas.drawRect(Rect.fromLTWH(x, y, step + .5, step + .5), paint);
      }
    }

    final angle = hsv.hue * math.pi / 180;
    final markerRadius = hsv.saturation * radius;
    final marker = center + Offset(math.cos(angle), math.sin(angle)) * markerRadius;
    canvas.drawCircle(marker, 8, Paint()..color = Colors.black..style = PaintingStyle.stroke..strokeWidth = 4);
    canvas.drawCircle(marker, 8, Paint()..color = Colors.white..style = PaintingStyle.stroke..strokeWidth = 2);
    canvas.drawCircle(center, radius, Paint()..color = Colors.white38..style = PaintingStyle.stroke..strokeWidth = 1);
  }

  @override
  bool shouldRepaint(covariant _HsvWheelPainter oldDelegate) => oldDelegate.hsv != hsv;
}

String _colorHex(Color color) => '#${color.toARGB32().toRadixString(16).padLeft(8, '0').substring(2).toUpperCase()}';

class PlaceholderPage extends StatelessWidget {
  const PlaceholderPage({super.key, required this.icon, required this.title, required this.text});
  final IconData icon; final String title; final String text;
  @override Widget build(BuildContext context) => Center(child: Column(mainAxisSize: MainAxisSize.min, children: [Icon(icon, size: 72), const SizedBox(height: 14), Text(title, style: Theme.of(context).textTheme.headlineMedium), const SizedBox(height: 8), Text(text)]));
}

String _fileSize(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
  return '${(bytes / 1024 / 1024).toStringAsFixed(1)} MB';
}

String _duration(double seconds) {
  final d = Duration(seconds: seconds.round());
  final h = d.inHours.toString().padLeft(2, '0');
  final m = (d.inMinutes % 60).toString().padLeft(2, '0');
  final s = (d.inSeconds % 60).toString().padLeft(2, '0');
  return '$h:$m:$s';
}
