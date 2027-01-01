import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/character_presentation.dart';

class CharacterSettings {
  CharacterSettings({
    Future<String?> Function()? read,
    Future<void> Function(String)? write,
  }) : _read = read ?? (() => SharedPreferencesAsync().getString(storageKey)),
       _write =
           write ??
           ((value) => SharedPreferencesAsync().setString(storageKey, value));

  static final instance = CharacterSettings();
  static const storageKey = 'selected_character_id';
  static const defaultCharacter = CharacterId.characterA;
  final Future<String?> Function() _read;
  final Future<void> Function(String) _write;
  final _selected = ValueNotifier<CharacterId>(defaultCharacter);
  ValueListenable<CharacterId> get selected => _selected;
  bool _hasSavedSelection = false;
  bool _saving = false;

  /// 是否有有效的已保存選擇；沒有時啟動後要先選角色。
  bool get hasSavedSelection => _hasSavedSelection;

  Future<void> load() async {
    CharacterId? saved;
    try {
      saved = switch (await _read()) {
        'character_a' => CharacterId.characterA,
        'character_b' => CharacterId.characterB,
        _ => null,
      };
    } catch (_) {
      // A missing/unreadable local preference must not prevent app startup.
    }
    _hasSavedSelection = saved != null;
    _selected.value = saved ?? defaultCharacter;
  }

  Future<void> select(CharacterId character, {bool immediately = false}) async {
    if (_saving) return;
    _saving = true;
    if (immediately) _selected.value = character;
    try {
      await _write(switch (character) {
        CharacterId.characterA => 'character_a',
        CharacterId.characterB => 'character_b',
      });
      _selected.value = character;
      _hasSavedSelection = true;
    } finally {
      _saving = false;
    }
  }
}
