import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

class RupiahField extends StatefulWidget {
  const RupiahField({
    super.key,
    required this.controller,
    required this.decoration,
    this.validator,
    this.style,
    this.enabled = true,
  });

  final TextEditingController controller;
  final InputDecoration decoration;
  final FormFieldValidator<String>? validator;
  final TextStyle? style;
  final bool enabled;

  @override
  State<RupiahField> createState() => _RupiahFieldState();
}

class _RupiahFieldState extends State<RupiahField> {
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(_focusChanged);
  }

  void _focusChanged() => setState(() {});

  @override
  void dispose() {
    _focus.removeListener(_focusChanged);
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final text = widget.controller.text;
        final base = widget.style ?? Theme.of(context).textTheme.bodyLarge!;
        final showPrefix = _focus.hasFocus || text.isNotEmpty;
        final prefix = showPrefix ? 'Rp ' : '';
        final sample = text.isEmpty ? (_focus.hasFocus ? '0' : widget.decoration.hintText ?? '') : text;
        final padding = widget.decoration.contentPadding ?? const EdgeInsets.symmetric(horizontal: 14);
        final available = constraints.maxWidth - padding.horizontal - 5;
        final painter = TextPainter(
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
          maxLines: 1,
        );
        var size = base.fontSize ?? 16;
        if (available > 0 && available.isFinite) {
          while (size > 5) {
            painter.text = TextSpan(text: '$prefix$sample', style: base.copyWith(fontSize: size));
            painter.layout();
            if (painter.width <= available) break;
            size -= 1;
          }
        }
        painter.dispose();
        final style = base.copyWith(fontSize: size);
        return TextFormField(
          controller: widget.controller,
          focusNode: _focus,
          enabled: widget.enabled,
          keyboardType: const TextInputType.numberWithOptions(),
          inputFormatters: const [RupiahInput()],
          decoration: widget.decoration.copyWith(
            hintText: _focus.hasFocus ? '0' : widget.decoration.hintText,
            prefix: showPrefix ? Text('Rp ', style: style) : null,
            hintStyle: style.copyWith(color: Theme.of(context).hintColor),
          ),
          style: style,
          validator: widget.validator,
        );
      },
    ),
  );
}

int rupiahAmount(String? text) =>
    int.tryParse((text ?? '').replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;
String rupiahDigits(int value) => NumberFormat.decimalPattern('id_ID').format(value);

class RupiahInput extends TextInputFormatter {
  const RupiahInput();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    if (!newValue.composing.isCollapsed) return newValue;
    final digits = newValue.text.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.isEmpty) return TextEditingValue.empty;
    if (digits.length > 13) return oldValue;
    final text = rupiahDigits(int.parse(digits));
    final offset = newValue.selection.extentOffset.clamp(
      0,
      newValue.text.length,
    ).toInt();
    final trailingDigits = newValue.text
        .substring(offset)
        .replaceAll(RegExp(r'[^0-9]'), '')
        .length;
    var caret = text.length;
    var remaining = trailingDigits;
    while (caret > 0 && remaining > 0) {
      caret--;
      if (text[caret] != '.') remaining--;
    }
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: caret),
    );
  }
}
