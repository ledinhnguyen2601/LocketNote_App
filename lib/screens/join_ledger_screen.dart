import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../data/expense_providers.dart';
import '../services/auth_service.dart';
import '../services/invite_service.dart';
import '../theme/app_colors.dart';
import '../theme/text_styles.dart';
import '../widgets/app_toast.dart';
import '../widgets/glass_card.dart';
import '../widgets/gradient_background.dart';

/// Formatter that automatically converts input to uppercase and inserts hyphen after 4 characters.
class InviteCodeInputFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    // Strip everything except alphanumeric
    final text = newValue.text.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '').toUpperCase();

    if (text.isEmpty) {
      return const TextEditingValue();
    }

    // Limit to max 8 Crockford chars
    final truncated = text.length > 8 ? text.substring(0, 8) : text;

    String formatted;
    if (truncated.length <= 4) {
      formatted = truncated;
    } else {
      formatted = '${truncated.substring(0, 4)}-${truncated.substring(4)}';
    }

    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: formatted.length),
    );
  }
}

class JoinLedgerScreen extends ConsumerStatefulWidget {
  final String? initialCode;

  const JoinLedgerScreen({super.key, this.initialCode});

  @override
  ConsumerState<JoinLedgerScreen> createState() => _JoinLedgerScreenState();
}

class _JoinLedgerScreenState extends ConsumerState<JoinLedgerScreen> {
  late final TextEditingController _controller;
  bool _isLoading = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    final normalized = widget.initialCode != null
        ? InviteService.normalizeCode(widget.initialCode!)
        : '';
    _controller = TextEditingController(text: normalized);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _handleJoin() async {
    final raw = _controller.text.trim();
    if (!InviteService.isValidFormat(raw)) {
      setState(() {
        _errorMessage = 'Mã mời không đúng định dạng. Mã gồm 8 ký tự (ví dụ: ABCD-2345)';
      });
      return;
    }

    final user = ref.read(authStateProvider).value;
    if (user == null) {
      setState(() {
        _errorMessage = 'Vui lòng đăng nhập để tham gia sổ nhóm';
      });
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final inviteService = ref.read(inviteServiceProvider);
      final joinedLedger = await inviteService.joinLedgerWithCode(
        code: raw,
        uid: user.uid,
        displayName: user.displayName ?? 'Thành viên',
      );

      // Set active ledger to the newly joined ledger
      await ref.read(activeLedgerIdProvider.notifier).setLedgerId(joinedLedger.id);
      ref.invalidate(userLedgersProvider);

      if (mounted) {
        AppToast.showSuccess(context, 'Đã tham gia sổ "${joinedLedger.name}"');
        // G12.6: After a successful join go to that ledger detail
        context.pushReplacement('/ledgers/${joinedLedger.id}');
      }
    } on InvalidInviteCodeException catch (e) {
      setState(() => _errorMessage = e.message);
    } on InviteExpiredException catch (e) {
      setState(() => _errorMessage = e.message);
    } on LedgerCapacityException catch (e) {
      setState(() => _errorMessage = e.message);
    } on AlreadyMemberException catch (e) {
      setState(() => _errorMessage = e.message);
    } catch (e) {
      setState(() => _errorMessage = 'Không thể tham gia: $e');
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isCodeValid = InviteService.isValidFormat(_controller.text);

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        leading: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          child: IconButton(
            icon: const Icon(Icons.arrow_back_ios_new_rounded),
            tooltip: 'Quay lại',
            onPressed: () => Navigator.of(context).pop(),
          ),
        ),
        title: const Text('Tham gia sổ nhóm'),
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
                      Container(
                        width: 60,
                        height: 60,
                        decoration: BoxDecoration(
                          color: (isDark ? AppColors.darkAccent : AppColors.lightAccent)
                              .withValues(alpha: 0.15),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          Icons.vpn_key_rounded,
                          size: 32,
                          color: isDark ? AppColors.darkAccent : AppColors.lightAccent,
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'Nhập mã mời',
                        style: AppTextStyles.heading.copyWith(
                          fontWeight: FontWeight.bold,
                          color: isDark
                              ? AppColors.darkTextPrimary
                              : AppColors.lightTextPrimary,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Nhập mã 8 ký tự do trưởng sổ cung cấp để tham gia quản lý chi tiêu chung.',
                        style: AppTextStyles.bodyMedium.copyWith(
                          color: isDark
                              ? AppColors.darkTextSecondary
                              : AppColors.lightTextSecondary,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 24),
                      TextField(
                        controller: _controller,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 4,
                          fontFamily: 'monospace',
                          color: isDark
                              ? AppColors.darkTextPrimary
                              : AppColors.lightTextPrimary,
                        ),
                        inputFormatters: [
                          InviteCodeInputFormatter(),
                        ],
                        onChanged: (_) {
                          if (_errorMessage != null) {
                            setState(() => _errorMessage = null);
                          } else {
                            setState(() {});
                          }
                        },
                        decoration: InputDecoration(
                          hintText: 'XXXX-XXXX',
                          hintStyle: TextStyle(
                            fontSize: 24,
                            letterSpacing: 4,
                            fontFamily: 'monospace',
                            color: isDark ? Colors.white24 : Colors.black26,
                          ),
                          filled: true,
                          fillColor: isDark
                              ? Colors.black.withValues(alpha: 0.25)
                              : Colors.grey.shade100,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(16),
                            borderSide: BorderSide(
                              color: isDark ? Colors.white12 : Colors.black12,
                            ),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(16),
                            borderSide: BorderSide(
                              color: isDark ? Colors.white12 : Colors.black12,
                            ),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(16),
                            borderSide: BorderSide(
                              color: isDark
                                  ? AppColors.darkAccent
                                  : AppColors.lightAccent,
                              width: 2,
                            ),
                          ),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 16,
                          ),
                        ),
                      ),
                      if (_errorMessage != null) ...[
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: (isDark ? AppColors.darkDanger : AppColors.lightDanger)
                                .withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                Icons.error_outline_rounded,
                                size: 16,
                                color: isDark
                                    ? AppColors.darkDanger
                                    : AppColors.lightDanger,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  _errorMessage!,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: isDark
                                        ? AppColors.darkDanger
                                        : AppColors.lightDanger,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: 24),
                      SizedBox(
                        width: double.infinity,
                        height: 48,
                        child: ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: isDark
                                ? AppColors.darkAccent
                                : AppColors.lightAccent,
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                            elevation: 0,
                          ),
                          onPressed: (_isLoading || !isCodeValid)
                              ? null
                              : _handleJoin,
                          child: _isLoading
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Text(
                                  'Tham gia sổ',
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                // Instructions
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Lưu ý:',
                        style: AppTextStyles.caption.copyWith(
                          fontWeight: FontWeight.bold,
                          color: isDark
                              ? AppColors.darkTextSecondary
                              : AppColors.lightTextSecondary,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '• Mã mời có hiệu lực trong 15 phút kể từ lúc tạo.\n'
                        '• Mỗi sổ nhóm có tối đa 5 thành viên.\n'
                        '• Sau khi tham gia, bạn có thể xem và ghi nhận chi tiêu chung cùng các thành viên khác.',
                        style: AppTextStyles.caption.copyWith(
                          height: 1.5,
                          color: isDark
                              ? AppColors.darkTextTertiary
                              : AppColors.lightTextTertiary,
                        ),
                      ),
                    ],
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
