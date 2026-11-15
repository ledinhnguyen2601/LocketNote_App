import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../services/auth_service.dart';
import '../services/invite_service.dart';
import '../theme/app_colors.dart';
import '../theme/text_styles.dart';
import '../widgets/app_toast.dart';
import '../widgets/glass_card.dart';
import '../widgets/gradient_background.dart';

class LedgerInviteScreen extends ConsumerStatefulWidget {
  final String ledgerId;

  const LedgerInviteScreen({super.key, required this.ledgerId});

  @override
  ConsumerState<LedgerInviteScreen> createState() => _LedgerInviteScreenState();
}

class _LedgerInviteScreenState extends ConsumerState<LedgerInviteScreen> {
  InviteInfo? _inviteInfo;
  bool _isLoading = true;
  String? _errorMessage;
  Timer? _countdownTimer;

  static const int _totalSeconds = 900; // 15 minutes

  @override
  void initState() {
    super.initState();
    _generateCode();
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    super.dispose();
  }

  Future<void> _generateCode() async {
    _countdownTimer?.cancel();
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    final user = ref.read(authStateProvider).value;
    if (user == null) {
      setState(() {
        _isLoading = false;
        _errorMessage = 'Vui lòng đăng nhập để tạo mã mời';
      });
      return;
    }

    try {
      final inviteService = ref.read(inviteServiceProvider);

      // If an existing code was generated in this session, cancel it first
      if (_inviteInfo != null) {
        await inviteService.cancelInviteCode(_inviteInfo!.code);
      }

      final info = await inviteService.generateInviteCode(
        ledgerId: widget.ledgerId,
        ownerUid: user.uid,
      );

      if (mounted) {
        setState(() {
          _inviteInfo = info;
          _isLoading = false;
        });
        _startTimer();
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = 'Không thể tạo mã mời: $e';
        });
      }
    }
  }

  void _startTimer() {
    _countdownTimer?.cancel();
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }

      if (_inviteInfo == null || _inviteInfo!.isExpired) {
        timer.cancel();
        // Auto-regenerate when expired while screen is still open (SPEC_GROUP G5)
        _generateCode();
      } else {
        setState(() {}); // Refresh countdown UI
      }
    });
  }

  Future<void> _cancelCode() async {
    if (_inviteInfo != null) {
      final inviteService = ref.read(inviteServiceProvider);
      await inviteService.cancelInviteCode(_inviteInfo!.code);
      if (mounted) {
        AppToast.showInfo(context, 'Đã hủy mã mời');
        context.pop();
      }
    } else if (mounted) {
      context.pop();
    }
  }

  void _copyToClipboard() {
    if (_inviteInfo == null) return;
    Clipboard.setData(ClipboardData(text: _inviteInfo!.code));
    AppToast.showSuccess(context, 'Đã sao chép mã mời: ${_inviteInfo!.code}');
  }

  String _formatDuration(Duration d) {
    final minutes = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final seconds = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final remaining = _inviteInfo?.remainingTime ?? Duration.zero;
    final progress = _inviteInfo != null
        ? (remaining.inSeconds / _totalSeconds).clamp(0.0, 1.0)
        : 0.0;

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        title: const Text('Mời thành viên'),
        backgroundColor: Colors.transparent,
        elevation: 0,
      ),
      body: GradientBackground(
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                GlassCard(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    children: [
                      Text(
                        'Mã mời tham gia sổ',
                        style: AppTextStyles.heading.copyWith(
                          fontWeight: FontWeight.bold,
                          color: isDark
                              ? AppColors.darkTextPrimary
                              : AppColors.lightTextPrimary,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Gửi mã này cho thành viên bạn muốn thêm vào sổ chi tiêu chung.',
                        style: AppTextStyles.bodyMedium.copyWith(
                          color: isDark
                              ? AppColors.darkTextSecondary
                              : AppColors.lightTextSecondary,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 28),

                      if (_isLoading)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 40),
                          child: CircularProgressIndicator.adaptive(),
                        )
                      else if (_errorMessage != null)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 24),
                          child: Column(
                            children: [
                              Icon(
                                Icons.error_outline_rounded,
                                size: 40,
                                color: isDark ? AppColors.darkDanger : AppColors.lightDanger,
                              ),
                              const SizedBox(height: 12),
                              Text(
                                _errorMessage!,
                                style: TextStyle(
                                  color: isDark ? AppColors.darkDanger : AppColors.lightDanger,
                                ),
                                textAlign: TextAlign.center,
                              ),
                              const SizedBox(height: 16),
                              ElevatedButton(
                                onPressed: _generateCode,
                                child: const Text('Thử lại'),
                              ),
                            ],
                          ),
                        )
                      else ...[
                        // Code display capsule
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
                          decoration: BoxDecoration(
                            color: isDark
                                ? Colors.black.withValues(alpha: 0.3)
                                : Colors.blue.shade50.withValues(alpha: 0.6),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: (isDark ? AppColors.darkAccent : AppColors.lightAccent)
                                  .withValues(alpha: 0.3),
                              width: 1.5,
                            ),
                          ),
                          child: SelectableText(
                            _inviteInfo!.code,
                            style: TextStyle(
                              fontSize: 32,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 4,
                              fontFamily: 'monospace',
                              color: isDark ? AppColors.darkAccent : AppColors.lightAccent,
                            ),
                          ),
                        ),
                        const SizedBox(height: 28),

                        // Countdown ring
                        SizedBox(
                          width: 100,
                          height: 100,
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              SizedBox(
                                width: 100,
                                height: 100,
                                child: CircularProgressIndicator(
                                  value: progress,
                                  strokeWidth: 6,
                                  backgroundColor: isDark ? Colors.white12 : Colors.black12,
                                  valueColor: AlwaysStoppedAnimation<Color>(
                                    progress > 0.25
                                        ? (isDark ? AppColors.darkAccent : AppColors.lightAccent)
                                        : (isDark ? AppColors.darkDanger : AppColors.lightDanger),
                                  ),
                                ),
                              ),
                              Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    _formatDuration(remaining),
                                    style: TextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.bold,
                                      fontFamily: 'monospace',
                                      color: isDark
                                          ? AppColors.darkTextPrimary
                                          : AppColors.lightTextPrimary,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    'còn lại',
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: isDark
                                          ? AppColors.darkTextTertiary
                                          : AppColors.lightTextTertiary,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 28),

                        // Action buttons
                        Row(
                          children: [
                            Expanded(
                              child: ElevatedButton.icon(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: isDark
                                      ? AppColors.darkAccent
                                      : AppColors.lightAccent,
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(vertical: 13),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  elevation: 0,
                                ),
                                onPressed: _copyToClipboard,
                                icon: const Icon(Icons.copy_rounded, size: 18),
                                label: const Text(
                                  'Sao chép',
                                  style: TextStyle(fontWeight: FontWeight.bold),
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: OutlinedButton.icon(
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: isDark ? AppColors.darkDanger : AppColors.lightDanger,
                                  side: BorderSide(
                                    color: (isDark ? AppColors.darkDanger : AppColors.lightDanger).withValues(alpha: 0.5),
                                  ),
                                  padding: const EdgeInsets.symmetric(vertical: 13),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                                onPressed: _cancelCode,
                                icon: const Icon(Icons.cancel_outlined, size: 18),
                                label: const Text(
                                  'Hủy mã',
                                  style: TextStyle(fontWeight: FontWeight.bold),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                // Honest Note / Explanation
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: Text(
                    '• Mã mời có hiệu lực tối đa 15 phút và tự động tạo mới khi hết giờ.\n'
                    '• Mỗi sổ nhóm có tối đa 5 thành viên. Mã có thể được dùng bởi nhiều người cho đến khi sổ đủ 5 người.',
                    style: AppTextStyles.caption.copyWith(
                      height: 1.5,
                      color: isDark ? AppColors.darkTextTertiary : AppColors.lightTextTertiary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
