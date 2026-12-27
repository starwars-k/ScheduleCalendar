import 'package:flutter/services.dart';

const int eventTitleMaxLength = 200;
const int eventNotesMaxLength = 4000;
const int jobTitleMaxLength = 120;
const int jobPlaceMaxLength = 200;
const int bonusTitleMaxLength = 120;
const int bonusNotesMaxLength = 4000;
const int todoTitleMaxLength = 200;
const int eventTypeNameMaxLength = 32;
const int inquiryCategoryMaxLength = 32;
const int inquiryTitleMaxLength = 200;
const int inquiryDetailsMaxLength = 10000;

String sanitizeInputText(String value, {bool trim = true}) {
  final sanitized = String.fromCharCodes(
    value.runes.where(
      (rune) =>
          !(rune < 0x20 && rune != 0x09 && rune != 0x0A && rune != 0x0D) &&
          !(rune >= 0x7F && rune <= 0x9F),
    ),
  );
  return trim ? sanitized.trim() : sanitized;
}

bool isWithinInputLimit(String value, int maxLength) =>
    sanitizeInputText(value).runes.length <= maxLength;

class SafeTextInputFormatter extends TextInputFormatter {
  const SafeTextInputFormatter();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final sanitized = sanitizeInputText(newValue.text, trim: false);
    if (sanitized == newValue.text) return newValue;

    final selectionOffset = newValue.selection.baseOffset.clamp(
      0,
      newValue.text.length,
    );
    final sanitizedOffset = sanitizeInputText(
      newValue.text.substring(0, selectionOffset),
      trim: false,
    ).length;
    return newValue.copyWith(
      text: sanitized,
      selection: TextSelection.collapsed(offset: sanitizedOffset),
      composing: TextRange.empty,
    );
  }
}

class CodePointLengthFormatter extends TextInputFormatter {
  const CodePointLengthFormatter(this.maxLength);

  final int maxLength;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    return newValue.text.runes.length <= maxLength ? newValue : oldValue;
  }
}
