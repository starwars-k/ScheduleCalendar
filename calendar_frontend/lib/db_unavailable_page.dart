import 'package:flutter/material.dart';

import 'backend_availability_service.dart';

class DbUnavailablePage extends StatefulWidget {
  const DbUnavailablePage({super.key});

  @override
  State<DbUnavailablePage> createState() => _DbUnavailablePageState();
}

class _DbUnavailablePageState extends State<DbUnavailablePage>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      BackendAvailabilityService.instance.checkDbStatus();
    }
  }

  @override
  Widget build(BuildContext context) {
    final service = BackendAvailabilityService.instance;
    return Material(
      color: Theme.of(context).colorScheme.surface,
      child: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: ValueListenableBuilder<bool>(
                valueListenable: service.lastCheckFailed,
                builder: (context, lastCheckFailed, _) {
                  final isJa = service.activeUserLanguage.value == 'ja';
                  return Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.cloud_off_outlined,
                        size: 64,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                      const SizedBox(height: 20),
                      Text(
                        isJa
                            ? 'サーバーが一時停止中です'
                            : 'Service Temporarily Unavailable',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        isJa
                            ? 'データベースの利用上限または接続障害により、現在データの取得・編集ができません。制限が解除され次第、自動で復帰します。'
                            : 'Data access and editing are currently paused due to a database usage limit or connection outage.',
                        textAlign: TextAlign.center,
                      ),
                      if (lastCheckFailed) ...[
                        const SizedBox(height: 12),
                        Text(
                          isJa
                              ? 'まだ復旧していません。時間をおいて再度お試しください。'
                              : 'Service is not back yet. Please try again later.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ),
                      ],
                      const SizedBox(height: 24),
                      ValueListenableBuilder<bool>(
                        valueListenable: service.isCheckingDbStatus,
                        builder: (context, isChecking, _) {
                          return SizedBox(
                            width: double.infinity,
                            child: ElevatedButton(
                              onPressed: isChecking
                                  ? null
                                  : () => service.checkDbStatus(
                                        allowLockOnFailure: true,
                                      ),
                              child: isChecking
                                  ? const SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : Text(isJa ? '再接続' : 'Reconnect'),
                            ),
                          );
                        },
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}
