import 'dart:math' as math;

import 'package:dropdown_button2/dropdown_button2.dart';
import 'package:flutter/material.dart';
import '../constants/constant.dart';
import '../theme/app_colors.dart';
import '../helper/app_text_style.dart';
import 'custom_rich_text.dart';

class CustomDropdownBtn<T> extends StatefulWidget {
  final List<DropdownMenuItem<T>>? items;
  final ValueChanged<T?>? onChanged;
  final T? value;
  final Widget? hint;
  final String? hintText, label;
  final double? btnWidth, btnHeight, dropDownMaxHeight;
  final bool isRequiredMark;
  final TextStyle? labelStyle;
  final BoxDecoration? btnDecoration;
  final EdgeInsetsGeometry? contentPadding;
  final bool isExpanded;
  final Widget? icon;

  const CustomDropdownBtn({
    super.key,
    required this.items,
    this.onChanged,
    this.value,
    this.hint,
    this.hintText,
    this.btnWidth,
    this.btnHeight,
    this.dropDownMaxHeight,
    this.label,
    this.labelStyle,
    this.isRequiredMark = false,
    this.btnDecoration,
    this.contentPadding,
    this.isExpanded = false,
    this.icon,
  });

  @override
  State<CustomDropdownBtn<T>> createState() => _CustomDropdownBtnState<T>();
}

class _CustomDropdownBtnState<T> extends State<CustomDropdownBtn<T>> {
  T? get _availableValue =>
      widget.items?.any((item) => item.value == widget.value) == true
      ? widget.value
      : null;

  late final _selection = ValueNotifier<T?>(_availableValue);

  @override
  void didUpdateWidget(covariant CustomDropdownBtn<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    _selection.value = _availableValue;
  }

  @override
  void dispose() {
    _selection.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) =>
        _buildDropdown(context, constraints.hasBoundedWidth),
  );

  Widget _buildDropdown(BuildContext context, bool hasBoundedWidth) {
    final items = widget.items ?? const [];
    final hint =
        widget.hint ??
        (widget.hintText == null
            ? null
            : Text(
                widget.hintText!,
                style: AppTextStyle.regular.copyWith(
                  fontSize: 12.5,
                  color: AppColors.of(context).secondaryText,
                ),
              ));
    final height = math.max(
      widget.btnHeight ?? (widget.isExpanded ? 42 : 36),
      MediaQuery.textScalerOf(context).scale(14) * 1.3 + 8,
    );
    final dropdown = DropdownButton2<T>(
      valueListenable: _selection,
      isExpanded: hasBoundedWidth || widget.btnWidth != null,
      underline: const SizedBox.shrink(),
      style: AppTextStyle.regular.copyWith(
        fontSize: 14,
        color: AppColors.of(context).primaryText,
      ),
      buttonStyleData: ButtonStyleData(
        width: widget.btnWidth,
        height: height,
        padding:
            widget.contentPadding ?? const EdgeInsets.symmetric(horizontal: 10),
        decoration:
            widget.btnDecoration ??
            BoxDecoration(
              color: AppColors.of(context).cardBackground,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Constants.instance.primary, width: 1.2),
            ),
      ),
      iconStyleData: IconStyleData(
        icon: widget.icon ?? const Icon(Icons.expand_more_rounded),
        iconSize: 20,
        iconEnabledColor: Constants.instance.primary,
        iconDisabledColor: AppColors.of(context).secondaryText,
      ),
      dropdownStyleData: DropdownStyleData(
        maxHeight: widget.dropDownMaxHeight ?? 380,
        decoration: BoxDecoration(
          color: AppColors.of(context).cardBackground,
          borderRadius: BorderRadius.circular(10),
        ),
      ),
      hint: hint == null ? null : _buttonLabel(hint),
      selectedItemBuilder: (_) => [
        for (final item in items) _buttonLabel(item.child),
      ],
      items: [
        for (final item in items)
          DropdownItem<T>(
            value: item.value,
            enabled: item.enabled,
            alignment: item.alignment,
            onTap: item.onTap,
            intrinsicHeight: true,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 44),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Align(
                  alignment: item.alignment,
                  widthFactor: 1,
                  heightFactor: 1,
                  child: item.child,
                ),
              ),
            ),
          ),
      ],
      onChanged: widget.onChanged,
    );

    if (widget.label == null) {
      return dropdown;
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: CustomRichText(
            text1: widget.label!,
            text2: widget.isRequiredMark ? "*" : null,
            style:
                widget.labelStyle ??
                AppTextStyle.medium.copyWith(
                  fontSize: 13,
                  color: AppColors.of(context).primaryText,
                ),
            style2: AppTextStyle.medium.copyWith(
              fontSize: 17,
              color: AppColors.of(context).errorRed,
            ),
          ),
        ),
        dropdown,
      ],
    );
  }

  Widget _buttonLabel(Widget child) => DefaultTextStyle.merge(
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
    softWrap: false,
    child: child,
  );
}
