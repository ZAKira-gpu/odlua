// ─────────────────────────────────────────
// Widgets: AuthTextField, AuthButton, AuthFooter, AuthCard, AuthBackdrop
// Description: Shared components used across all auth screens, in the
//              Odlua brand style (cream paper, deep green, radius 24).
//              Fields move to the next one when "OK/Next" is pressed.
// ─────────────────────────────────────────

import 'package:flutter/material.dart';
import 'package:odlua/layout/seller/seller_page/seller_page_data.dart';

class AuthTextField extends StatelessWidget {
  final String label;
  final String? hintText;
  final bool obscureText;
  final TextInputType keyboardType;
  final TextEditingController? controller;
  final String? Function(String?)? validator;
  final Widget? suffixIcon;
  final void Function(String)? onChanged;
  final FocusNode? focusNode;
  final IconData prefixIcon;

  /// Keyboard action. Defaults to "next" (jumps to the next field).
  final TextInputAction textInputAction;

  /// Called when the keyboard action is pressed. When null and the action is
  /// "next", focus moves to the next field automatically.
  final void Function(String)? onSubmitted;
  final Iterable<String>? autofillHints;

  const AuthTextField({
    super.key,
    required this.label,
    this.hintText,
    this.obscureText = false,
    this.keyboardType = TextInputType.text,
    this.controller,
    this.validator,
    this.suffixIcon,
    this.onChanged,
    this.focusNode,
    this.textInputAction = TextInputAction.next,
    this.onSubmitted,
    this.autofillHints,
    required this.prefixIcon,
  });

  @override
  Widget build(BuildContext context) {
    OutlineInputBorder border(Color c, [double w = 1]) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: c, width: w),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w700,
            color: SpColors.text2,
          ),
        ),
        const SizedBox(height: 8),
        TextFormField(
          controller: controller,
          focusNode: focusNode,
          obscureText: obscureText,
          keyboardType: keyboardType,
          validator: validator,
          onChanged: onChanged,
          textInputAction: textInputAction,
          autofillHints: autofillHints,
          onFieldSubmitted: (v) {
            if (onSubmitted != null) {
              onSubmitted!(v);
            } else if (textInputAction == TextInputAction.next) {
              FocusScope.of(context).nextFocus();
            }
          },
          style: const TextStyle(
            fontSize: 15.5,
            fontWeight: FontWeight.w600,
            color: SpColors.green,
          ),
          cursorColor: SpColors.green,
          decoration: InputDecoration(
            hintText: hintText,
            hintStyle: TextStyle(
              color: SpColors.text2.withValues(alpha: 0.55),
              fontWeight: FontWeight.w500,
            ),
            prefixIcon: Icon(prefixIcon, color: SpColors.green, size: 20),
            suffixIcon: suffixIcon,
            filled: true,
            fillColor: SpColors.paper,
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
            border: border(SpColors.line),
            enabledBorder: border(SpColors.line),
            focusedBorder: border(SpColors.green, 1.6),
            errorBorder: border(SpColors.danger),
            focusedErrorBorder: border(SpColors.danger, 1.6),
            errorStyle: const TextStyle(color: SpColors.danger),
          ),
        ),
      ],
    );
  }
}

class AuthButton extends StatelessWidget {
  final String text;
  final VoidCallback onPressed;
  final bool isLoading;

  const AuthButton({
    super.key,
    required this.text,
    required this.onPressed,
    this.isLoading = false,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 52,
      child: ElevatedButton(
        onPressed: isLoading ? null : onPressed,
        style: ElevatedButton.styleFrom(
          backgroundColor: SpColors.green,
          disabledBackgroundColor: SpColors.green.withValues(alpha: 0.6),
          foregroundColor: Colors.white,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
          ),
        ),
        child: isLoading
            ? const SizedBox(
                height: 22,
                width: 22,
                child: CircularProgressIndicator(
                  color: Colors.white,
                  strokeWidth: 2.4,
                ),
              )
            : Text(
                text,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                ),
              ),
      ),
    );
  }
}

/// Secondary (outlined) brand button.
class AuthOutlineButton extends StatelessWidget {
  final String text;
  final VoidCallback onPressed;
  const AuthOutlineButton({super.key, required this.text, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 50,
      child: OutlinedButton(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          backgroundColor: SpColors.paper,
          foregroundColor: SpColors.green,
          side: const BorderSide(color: SpColors.line, width: 1.4),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        ),
        child: Text(text,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
      ),
    );
  }
}

/// Paper card holding a form.
class AuthCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  const AuthCard({super.key, required this.child, this.padding = const EdgeInsets.all(22)});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      constraints: const BoxConstraints(maxWidth: 440),
      padding: padding,
      decoration: BoxDecoration(
        color: SpColors.paper,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: SpColors.line),
        boxShadow: [
          BoxShadow(
            color: SpColors.green.withValues(alpha: 0.06),
            blurRadius: 24,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: child,
    );
  }
}

/// Cream page background with the soft brand shapes used across the app.
class AuthBackdrop extends StatelessWidget {
  final Widget child;
  const AuthBackdrop({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: SpColors.cream,
      child: Stack(
        children: [
          PositionedDirectional(
            top: -90,
            end: -70,
            child: _blob(230, SpTint.share.shape.withValues(alpha: 0.55)),
          ),
          PositionedDirectional(
            top: 120,
            start: -80,
            child: _blob(150, SpTint.discover.shape.withValues(alpha: 0.45)),
          ),
          PositionedDirectional(
            bottom: -70,
            end: -40,
            child: _blob(170, SpTint.taste.shape.withValues(alpha: 0.45)),
          ),
          child,
        ],
      ),
    );
  }

  Widget _blob(double size, Color c) => IgnorePointer(
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(color: c, shape: BoxShape.circle),
        ),
      );
}

class AuthFooter extends StatelessWidget {
  final String text;
  final String actionText;
  final VoidCallback onActionPressed;

  const AuthFooter({
    super.key,
    required this.text,
    required this.actionText,
    required this.onActionPressed,
  });

  @override
  Widget build(BuildContext context) {
    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(text, style: const TextStyle(color: SpColors.text2, fontSize: 14)),
        TextButton(
          onPressed: onActionPressed,
          style: TextButton.styleFrom(
            foregroundColor: SpColors.green,
            minimumSize: const Size(44, 44),
          ),
          child: Text(
            actionText,
            style: const TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 14,
              decoration: TextDecoration.underline,
              decorationColor: SpColors.saffron,
              decorationThickness: 2,
            ),
          ),
        ),
      ],
    );
  }
}

class OTPInput extends StatelessWidget {
  final int length;
  final void Function(String) onCompleted;

  const OTPInput({
    super.key,
    required this.length,
    required this.onCompleted,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: List.generate(
        length,
        (index) => SizedBox(
          width: 50,
          child: TextField(
            textAlign: TextAlign.center,
            keyboardType: TextInputType.number,
            maxLength: 1,
            decoration: InputDecoration(
              counterText: '',
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            onChanged: (value) {
              if (value.length == 1) {
                FocusScope.of(context).nextFocus();
              }
            },
          ),
        ),
      ),
    );
  }
}
