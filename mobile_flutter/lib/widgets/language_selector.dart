import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Explicit language choices for account settings.
class LanguageSelectorBadge extends StatelessWidget {
  final bool isUzbek;
  final ValueChanged<bool> onSelectLang;

  const LanguageSelectorBadge({
    super.key,
    required this.isUzbek,
    required this.onSelectLang,
  });

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0xFFF1F5FC),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE5EBF4)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(3),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final uz in [true, false])
              Semantics(
                key: ValueKey(uz ? 'language-uz' : 'language-ru'),
                selected: uz == isUzbek,
                child: TextButton(
                  onPressed: () {
                    if (uz == isUzbek) return;
                    HapticFeedback.selectionClick();
                    onSelectLang(uz);
                  },
                  style: TextButton.styleFrom(
                    minimumSize: const Size(48, 48),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    foregroundColor: uz == isUzbek
                        ? const Color(0xFF2864EE)
                        : const Color(0xFF64748B),
                    backgroundColor: uz == isUzbek
                        ? Colors.white
                        : Colors.transparent,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: Text(
                    uz ? 'UZ' : 'RU',
                    semanticsLabel: uz ? 'O‘zbekcha' : 'Русский',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
