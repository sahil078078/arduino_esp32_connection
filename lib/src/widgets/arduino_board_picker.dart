import 'package:flutter/material.dart';

import '../commons/btn/custom_close_btn.dart';
import '../commons/btn/custom_icon_btn.dart';
import '../commons/custom_form_field.dart';
import '../models/arduino_workbench_model.dart';
import '../theme/app_colors.dart';

class ArduinoBoardPicker extends StatefulWidget {
  const ArduinoBoardPicker({super.key, this.selected});

  final ArduinoBoard? selected;

  static Future<ArduinoBoard?> show(
    BuildContext context,
    ArduinoBoard? current,
  ) => showModalBottomSheet<ArduinoBoard>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    builder: (_) => ArduinoBoardPicker(selected: current),
  );

  @override
  State<ArduinoBoardPicker> createState() => _ArduinoBoardPickerState();
}

class _ArduinoBoardPickerState extends State<ArduinoBoardPicker> {
  late final _catalog = ArduinoBoard.catalog;
  final _search = TextEditingController();
  final _results = ScrollController();
  String _query = '';

  @override
  void initState() {
    super.initState();
    _search.addListener(_searchChanged);
  }

  @override
  void dispose() {
    _search.dispose();
    _results.dispose();
    super.dispose();
  }

  void _searchChanged() {
    if (_query == _search.text) return;
    if (_results.hasClients) _results.jumpTo(0);
    setState(() => _query = _search.text);
  }

  @override
  Widget build(BuildContext context) {
    final palette = AppColors.of(context);
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: keyboard),
      child: FractionallySizedBox(
        heightFactor: keyboard > 0 ? 1 : .88,
        child: SafeArea(
          top: false,
          minimum: const EdgeInsets.all(16),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Choose a board',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                  const CustomCloseBtn(),
                ],
              ),
              const SizedBox(height: 12),
              CustomFormField(
                controller: _search,
                hintText: 'Search boards, chips, or FQBN',
                prefix: const Icon(Icons.search_rounded),
                textInputAction: TextInputAction.search,
                suffix: _query.isEmpty
                    ? null
                    : Tooltip(
                        message: 'Clear board search',
                        child: CustomIconBtn(
                          onTap: _search.clear,
                          bgColor: Colors.transparent,
                          svg: const Icon(Icons.close_rounded, size: 19),
                        ),
                      ),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: FutureBuilder<List<ArduinoBoard>>(
                  future: _catalog,
                  builder: (context, snapshot) {
                    final boards = snapshot.data;
                    if (boards == null) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    final matches = ArduinoBoard.searchPicker(boards, _query);
                    if (matches.isEmpty) {
                      return const Center(
                        child: Text(
                          'No matching boards. Try a board name or chip.',
                          textAlign: TextAlign.center,
                        ),
                      );
                    }
                    return ListView.separated(
                      controller: _results,
                      keyboardDismissBehavior:
                          ScrollViewKeyboardDismissBehavior.onDrag,
                      itemCount: matches.length,
                      separatorBuilder: (_, _) => const Divider(),
                      itemBuilder: (context, index) {
                        final board = matches[index];
                        final current = widget.selected;
                        final selected = current?.fqbn == board.fqbn;
                        return ListTile(
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 8,
                          ),
                          selected: selected,
                          selectedTileColor: palette.lightOrange,
                          selectedColor: palette.primaryText,
                          dense: true,
                          title: Text(board.name),
                          subtitle: Text(
                            '${board.fqbn} · ${board.supportsUsb ? 'USB upload' : 'Firmware export'}',
                            style: TextStyle(color: palette.secondaryText),
                          ),
                          trailing: Icon(
                            selected ? Icons.check_circle : Icons.chevron_right,
                            color: selected ? palette.warningAmber : null,
                            size: 20,
                          ),
                          onTap: () => Navigator.pop(
                            context,
                            selected ? current : board,
                          ),
                        );
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
