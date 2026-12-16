import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:odlua/utils/constants/image_strings.dart';
import 'package:odlua/utils/services/app_update_service.dart';

/// Blocking "update required" screen. Shown above the whole app (outside the
/// navigator), so it has its own ScaffoldMessenger and can't be popped.
class ForceUpdateScreen extends StatelessWidget {
  final String updateMessage;
  final String storeUrl;
  final String? buttonText;

  const ForceUpdateScreen({
    super.key,
    required this.updateMessage,
    required this.storeUrl,
    this.buttonText,
  });

  @override
  Widget build(BuildContext context) {
    return ScaffoldMessenger(
      child: PopScope(
        canPop: false, // Back button can't dismiss the gate
        child: _ForceUpdateBody(
          updateMessage: updateMessage,
          storeUrl: storeUrl,
          buttonText: buttonText,
        ),
      ),
    );
  }
}

class _ForceUpdateBody extends StatefulWidget {
  final String updateMessage;
  final String storeUrl;
  final String? buttonText;

  const _ForceUpdateBody({
    required this.updateMessage,
    required this.storeUrl,
    this.buttonText,
  });

  @override
  State<_ForceUpdateBody> createState() => _ForceUpdateBodyState();
}

class _ForceUpdateBodyState extends State<_ForceUpdateBody> {
  static const Color _brandColor = Color(0xFF173B2F);
  bool _opening = false;

  Future<void> _openStore() async {
    if (_opening) return;
    setState(() => _opening = true);
    final targetUrl = widget.storeUrl.trim().isNotEmpty
        ? widget.storeUrl.trim()
        : AppUpdateService.defaultStoreUrl;
    bool launched = false;
    try {
      final url = Uri.parse(targetUrl);
      launched = await launchUrl(url, mode: LaunchMode.externalApplication);
      if (!launched) {
        launched = await launchUrl(url, mode: LaunchMode.platformDefault);
      }
    } catch (_) {
      launched = false;
    }
    if (!mounted) return;
    setState(() => _opening = false);
    if (!launched) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('force_update_store_error'.tr()),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.of(context).size.width;
    final compact = width < 360;

    return Scaffold(
      backgroundColor: _brandColor,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: EdgeInsets.symmetric(
                horizontal: compact ? 16 : 24, vertical: 32),
            child: Container(
              constraints: const BoxConstraints(maxWidth: 400),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(28),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.25),
                    blurRadius: 24,
                    offset: const Offset(0, 10),
                  ),
                ],
              ),
              padding: EdgeInsets.all(compact ? 20 : 28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 90,
                    height: 90,
                    decoration: BoxDecoration(
                      color: _brandColor.withValues(alpha: 0.1),
                      shape: BoxShape.circle,
                    ),
                    child: Center(
                      child: SvgPicture.asset(
                        NImages.logoSymbol,
                        width: 50,
                        height: 50,
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    'force_update_title'.tr(),
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      color: Colors.black87,
                      letterSpacing: -0.3,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    widget.updateMessage.isNotEmpty
                        ? widget.updateMessage
                        : 'force_update_message'.tr(),
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      color: Colors.grey.shade700,
                      height: 1.5,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 28),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: _opening ? null : _openStore,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _brandColor,
                        foregroundColor: Colors.white,
                        disabledBackgroundColor:
                            _brandColor.withValues(alpha: 0.7),
                        minimumSize: const Size.fromHeight(52),
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(Icons.system_update_alt_rounded,
                              size: 20, color: Colors.white),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              widget.buttonText ?? 'force_update_button'.tr(),
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
