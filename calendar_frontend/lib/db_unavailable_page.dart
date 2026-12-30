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
              child: ValueListenableBuilder<BackendAvailabilityStatus>(
                valueListenable: service.status,
                builder: (context, status, _) {
                  final isJa = service.activeUserLanguage.value == 'ja';
                  final title = switch (status) {
                    BackendAvailabilityStatus.offline =>
                      isJa ? 'インターネット接続がありません' : 'You appear to be offline',
                    BackendAvailabilityStatus.coldStart =>
                      isJa ? 'サーバーを起動しています' : 'Starting the server',
                    BackendAvailabilityStatus.limitReached =>
                      isJa
                          ? '利用上限により一時的に利用できません'
                          : 'Temporarily unavailable due to usage limits',
                    BackendAvailabilityStatus.unavailable =>
                      isJa
                          ? '利用上限またはメンテナンスにより一時的に利用できません'
                          : 'Temporarily unavailable due to usage limits or maintenance',
                    _ => isJa ? 'サーバーが一時停止中です' : 'Service Temporarily Unavailable',
                  };
                  final reason = switch (status) {
                    BackendAvailabilityStatus.offline =>
                      isJa ? 'インターネット接続を確認してください。' : 'Check your internet connection.',
                    BackendAvailabilityStatus.coldStart =>
                      isJa ? 'サーバーの準備が完了するまでお待ちください。' : 'Please wait while the server becomes ready.',
                    BackendAvailabilityStatus.limitReached =>
                      isJa ? '利用上限が解除されるまでお待ちください。' : 'Please wait until the usage limit is lifted.',
                    BackendAvailabilityStatus.unavailable =>
                      isJa ? '利用上限またはメンテナンスのため利用できません。' : 'Temporary usage limits or maintenance are preventing access.',
                    _ => isJa ? 'しばらくしてから再試行してください。' : 'Please try again later.',
                  };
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
                        title,
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        reason,
                        textAlign: TextAlign.center,
                      ),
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
                                  : Text(isJa ? '再確認' : 'Check Again'),
                            ),
                          );
                        },
                      ),
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton(
                          onPressed: service.enterTrialMode,
                          child: Text(
                            isJa ? 'お試しモードで開く' : 'Open Trial Mode',
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      ValueListenableBuilder<int>(
                        valueListenable: service.secondsUntilAutoCheck,
                        builder: (context, seconds, _) {
                          return Text(
                            isJa
                                ? '$seconds秒後に自動で再確認します'
                                : 'Auto-checking again in ${seconds}s',
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.bodySmall,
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
