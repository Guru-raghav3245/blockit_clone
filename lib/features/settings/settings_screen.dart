import '../../core/widgets/motion.dart';
import 'package:flutter/material.dart';
import '../../core/constants/app_constants.dart';
import '../../core/utils/haptics.dart';
import '../../core/utils/platform_channel_helper.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen>
    with WidgetsBindingObserver {
  bool _isDeviceAdminActive = false;
  bool _isAccessibilityEnabled = false;
  bool _isReelsBlockingEnabled = false;
  bool _isNotificationAccessEnabled = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _checkStatuses();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _checkStatuses();
  }

  Future<void> _checkStatuses() async {
    final admin = await PlatformChannelHelper.isDeviceAdminActive();
    final accessibility =
        await PlatformChannelHelper.isAccessibilityServiceEnabled();
    final reelsBlocking = await PlatformChannelHelper.isReelsBlockingEnabled();
    final notificationAccess =
        await PlatformChannelHelper.isNotificationAccessEnabled();

    if (mounted) {
      setState(() {
        _isDeviceAdminActive = admin;
        _isAccessibilityEnabled = accessibility;
        _isReelsBlockingEnabled = reelsBlocking;
        _isNotificationAccessEnabled = notificationAccess;
      });
    }
  }

  void _showAccessibilityRequiredDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppConstants.cardColor,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: const Text(
          'Permission Required',
          style: TextStyle(
            color: AppConstants.textPrimary,
            fontWeight: FontWeight.bold,
          ),
        ),
        content: const Text(
          'Blocking Instagram Reels needs Accessibility Service permission to detect the Reels tab. Please enable "Blockit Accessibility" in the settings.',
          style: TextStyle(color: AppConstants.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text(
              'Cancel',
              style: TextStyle(color: AppConstants.textMuted),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppConstants.primaryAccent,
              foregroundColor: AppConstants.textDark,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            onPressed: () async {
              Navigator.pop(context);
              await PlatformChannelHelper.openAccessibilitySettings();
              await _checkStatuses();
            },
            child: const Text(
              'Open Settings',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _stagger(List<Widget> items, [int start = 0]) => [
    for (var i = 0; i < items.length; i++)
      FadeSlideIn(index: start + i, child: items[i]),
  ];

  @override
  Widget build(BuildContext context) {
    final isLandscape =
        MediaQuery.of(context).orientation == Orientation.landscape;
    final permissions = <Widget>[
      const _SectionLabel(label: 'PERMISSIONS'),
      const SizedBox(height: 16),

      _PermissionTile(
        icon: Icons.security_rounded,
        title: 'Device Admin',
        subtitle: 'Optional: turns the screen off on demand',
        isActive: _isDeviceAdminActive,
        onTap: _isDeviceAdminActive
            ? null
            : () async {
                try {
                  await PlatformChannelHelper.openDeviceAdminSettings();
                } catch (e) {
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          'Could not open Device Admin settings: $e',
                        ),
                      ),
                    );
                  }
                }
              },
      ),

      const SizedBox(height: 12),

      _PermissionTile(
        icon: Icons.accessibility_new_rounded,
        title: 'Accessibility Service',
        subtitle: 'Required for Instagram Reels blocking',
        isActive: _isAccessibilityEnabled,
        onTap: _isAccessibilityEnabled
            ? null
            : () async {
                await PlatformChannelHelper.openAccessibilitySettings();
              },
        hint: _isAccessibilityEnabled
            ? null
            : 'Find "Blockit Accessibility" in the list and enable it',
      ),

      const SizedBox(height: 12),

      _PermissionTile(
        icon: Icons.notifications_active_rounded,
        title: 'Notification Access',
        subtitle: 'Required to show notifications during focus sessions',
        isActive: _isNotificationAccessEnabled,
        onTap: _isNotificationAccessEnabled
            ? null
            : () async {
                await PlatformChannelHelper.openNotificationListenerSettings();
              },
        hint: _isNotificationAccessEnabled
            ? null
            : 'Find "Blockit Notification Access" in the list and enable it',
      ),
    ];
    final blocking = <Widget>[
      const _SectionLabel(label: 'CONTENT BLOCKING'),
      const SizedBox(height: 16),

      _PermissionTile(
        icon: Icons.video_library_rounded,
        title: 'Block Instagram Reels',
        subtitle: 'Automatically blocks Reels tab and feed • Shows overlay',
        isActive: _isReelsBlockingEnabled,
        onTap: () async {
          final newValue = !_isReelsBlockingEnabled;
          if (newValue && !_isAccessibilityEnabled) {
            _showAccessibilityRequiredDialog();
            return;
          }
          await PlatformChannelHelper.enableReelsBlocking(newValue);
          if (mounted) {
            setState(() => _isReelsBlockingEnabled = newValue);
          }
        },
      ),

      const SizedBox(height: 12),

      _PermissionTile(
        icon: Icons.accessibility_new_rounded,
        title: 'Accessibility Service',
        subtitle: 'Required for Reels-tab detection',
        isActive: _isAccessibilityEnabled,
        onTap: _isAccessibilityEnabled
            ? null
            : () async {
                await PlatformChannelHelper.openAccessibilitySettings();
              },
        hint: _isAccessibilityEnabled
            ? null
            : 'Find "Blockit Accessibility" in the list and enable it',
      ),

      if (_isReelsBlockingEnabled)
        const Padding(
          padding: EdgeInsets.only(top: 8, left: 20),
          child: Text(
            "When Reels is detected, you'll see a brief overlay and be taken back.",
            style: TextStyle(
              fontSize: 13,
              color: AppConstants.textMuted,
              height: 1.4,
            ),
          ),
        ),

      const SizedBox(height: 32),
      const _SectionLabel(label: 'FEEDBACK'),
      const SizedBox(height: 16),

      _PermissionTile(
        icon: Icons.vibration_rounded,
        title: 'Haptics',
        subtitle: 'Vibrate on key taps and session events',
        isActive: Haptics.enabled,
        onTap: () async {
          await Haptics.setEnabled(!Haptics.enabled);
          Haptics.selection();
          if (mounted) setState(() {});
        },
      ),
    ];

    return Scaffold(
      backgroundColor: AppConstants.backgroundColor,
      appBar: isLandscape
          ? null
          : AppBar(
              automaticallyImplyLeading: false,
              title: const Text('SETTINGS'),
              centerTitle: true,
            ),
      body: SafeArea(
        top: isLandscape,
        bottom: false,
        child: isLandscape
            ? Padding(
                padding: const EdgeInsets.fromLTRB(0, 8, 16, 12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: ListView(children: _stagger(permissions))),
                    const SizedBox(width: 16),
                    Expanded(
                      child: ListView(
                        children: _stagger(blocking, permissions.length),
                      ),
                    ),
                  ],
                ),
              )
            : ListView(
                padding: const EdgeInsets.fromLTRB(24, 16, 24, 110),
                children: [
                  ..._stagger(permissions),
                  const FadeSlideIn(index: 6, child: SizedBox(height: 32)),
                  ..._stagger(blocking, permissions.length),
                ],
              ),
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  final String label;
  const _SectionLabel({required this.label});

  @override
  Widget build(BuildContext context) {
    return Text(
      label,
      style: const TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w700,
        color: AppConstants.textMuted,
        letterSpacing: 2.0,
      ),
    );
  }
}

class _PermissionTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final bool isActive;
  final VoidCallback? onTap;
  final String? hint;

  const _PermissionTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.isActive,
    this.onTap,
    this.hint,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Pressable(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: AppConstants.cardColor,
              // Square bottom corners when the hint box is attached below
              borderRadius: hint != null && !isActive
                  ? const BorderRadius.vertical(top: Radius.circular(16))
                  : BorderRadius.circular(20),
              border: Border.all(
                color: isActive
                    ? AppConstants.successGreen.withOpacity(0.4)
                    : AppConstants.borderColor,
              ),
            ),
            child: Row(
              children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: isActive
                        ? AppConstants.successGreen.withOpacity(0.15)
                        : AppConstants.borderColor.withOpacity(0.5),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(
                    icon,
                    size: 26,
                    color: isActive
                        ? AppConstants.successGreen
                        : AppConstants.textMuted,
                  ),
                ),
                const SizedBox(width: 18),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w600,
                          color: AppConstants.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        subtitle,
                        style: const TextStyle(
                          fontSize: 14,
                          color: AppConstants.textSecondary,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                if (isActive)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: AppConstants.successGreen.withOpacity(0.2),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Text(
                      'Active',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: AppConstants.successGreen,
                      ),
                    ),
                  )
                else
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: AppConstants.primaryAccent,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Text(
                      'Enable',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: AppConstants.textDark,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        if (hint != null && !isActive)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 16),
            decoration: BoxDecoration(
              color: AppConstants.borderColor.withOpacity(0.4),
              borderRadius: const BorderRadius.only(
                bottomLeft: Radius.circular(16),
                bottomRight: Radius.circular(16),
              ),
              border: const Border(
                left: BorderSide(color: AppConstants.borderColor),
                right: BorderSide(color: AppConstants.borderColor),
                bottom: BorderSide(color: AppConstants.borderColor),
              ),
            ),
            child: Text(
              hint!,
              style: const TextStyle(
                fontSize: 13.5,
                color: AppConstants.primaryAccent,
                height: 1.5,
              ),
            ),
          ),
      ],
    );
  }
}
