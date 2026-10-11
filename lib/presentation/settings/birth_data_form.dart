/// 出生情報の入力・編集。
///
/// 出生地は**同梱した一覧から選ぶ**か、直接入力する
/// （docs/decisions.md の D-11。当初は手入力のみだった）。
/// バックエンドを使わない方針なのでオンラインの地名検索は行わない。
/// 一覧はアプリに同梱したデータだけを引く。
///
/// 出生時刻は壁時計時刻として扱う。端末のタイムゾーンは一切使わない。
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/chart_providers.dart';
import '../../application/storage_providers.dart';
import '../../core/time_zone.dart';
import '../../domain/model/birth_data.dart';
import 'place_picker_sheet.dart';

/// 保存済みの出生情報を読み戻すまで入力欄を組まない。
///
/// **入力欄は `initState` で provider の値を 1 度だけ写し取る。** 読み戻しの
/// 完了前に組むと空の状態を写してしまい、保存済みの出生情報があるのに
/// 「未設定」に見える。`HomeShell` は `IndexedStack` で起動時に設定タブまで
/// 組むので、待たない実装では必ずこの順序になる。
///
/// 読み戻しに失敗した場合は入力欄を出す（編集できないほうが困る）。
/// 読めなかったことだけ添える。
class BirthDataForm extends ConsumerWidget {
  const BirthDataForm({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ref.watch(restoreSavedStateProvider).when(
          loading: () => const Padding(
            padding: EdgeInsets.symmetric(vertical: 24),
            child: Center(child: CircularProgressIndicator()),
          ),
          error: (error, _) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                '保存済みの出生情報を読み込めませんでした。入力して保存できます。',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.error,
                ),
              ),
              const SizedBox(height: 12),
              const _BirthDataFields(),
            ],
          ),
          data: (_) => const _BirthDataFields(),
        );
  }
}

class _BirthDataFields extends ConsumerStatefulWidget {
  const _BirthDataFields();

  @override
  ConsumerState<_BirthDataFields> createState() => _BirthDataFieldsState();
}

class _BirthDataFieldsState extends ConsumerState<_BirthDataFields> {
  final _formKey = GlobalKey<FormState>();

  late TextEditingController _name;
  late TextEditingController _placeName;
  late TextEditingController _latitude;
  late TextEditingController _longitude;
  late TextEditingController _timeZone;

  DateTime _date = DateTime(1994, 2, 4);
  TimeOfDay _time = const TimeOfDay(hour: 20, minute: 1);

  /// DST 切替で時刻が一意に定まらない可能性。
  bool _ambiguous = false;
  String? _zoneError;

  @override
  void initState() {
    super.initState();
    final existing = ref.read(birthDataProvider);

    _name = TextEditingController(text: existing?.name ?? '');
    _placeName = TextEditingController(text: existing?.placeName ?? '');
    _latitude = TextEditingController(
      text: existing?.latitude.toString() ?? '',
    );
    _longitude = TextEditingController(
      text: existing?.longitude.toString() ?? '',
    );
    _timeZone = TextEditingController(
      text: existing?.timeZoneId ?? 'Asia/Tokyo',
    );

    if (existing != null) {
      _date = DateTime(
        existing.localWallClock.year,
        existing.localWallClock.month,
        existing.localWallClock.day,
      );
      _time = TimeOfDay(
        hour: existing.localWallClock.hour,
        minute: existing.localWallClock.minute,
      );
    }
    _checkTimeZone();
  }

  @override
  void dispose() {
    _name.dispose();
    _placeName.dispose();
    _latitude.dispose();
    _longitude.dispose();
    _timeZone.dispose();
    super.dispose();
  }

  DateTime get _wallClock => DateTime(
        _date.year,
        _date.month,
        _date.day,
        _time.hour,
        _time.minute,
      );

  /// タイムゾーンの実在と、DST による曖昧さを調べる。
  void _checkTimeZone() {
    final zoneId = _timeZone.text.trim();
    if (zoneId.isEmpty) {
      setState(() {
        _zoneError = null;
        _ambiguous = false;
      });
      return;
    }

    try {
      final resolved = TimeZoneService.resolve(
        zoneId: zoneId,
        localWallClock: _wallClock,
      );
      setState(() {
        _zoneError = null;
        _ambiguous = resolved.isAmbiguous;
      });
    } on Object {
      setState(() {
        _zoneError = 'タイムゾーンが見つかりません';
        _ambiguous = false;
      });
    }
  }

  /// 一覧から選んだ地点を入力欄へ書き写す。
  ///
  /// **保存するのは書き写した値だけ。** 地点データへの参照は残さない。
  /// 選んだあとで緯度・経度を手で直してもよい。
  Future<void> _pickPlace() async {
    final place = await showPlacePickerSheet(context);
    if (place == null || !mounted) return;

    setState(() {
      _placeName.text = place.birthDataPlaceName;
      _latitude.text = place.latitude.toString();
      _longitude.text = place.longitude.toString();
      _timeZone.text = place.timeZoneId;
    });
    // 地点が変わればタイムゾーンも変わる。DST の曖昧さを見直す。
    _checkTimeZone();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    if (_zoneError != null) return;

    final birthData = BirthData(
      id: ref.read(birthDataProvider)?.id ?? 'self',
      name: _name.text.trim(),
      localWallClock: _wallClock,
      timeZoneId: _timeZone.text.trim(),
      placeName: _placeName.text.trim(),
      latitude: double.parse(_latitude.text.trim()),
      longitude: double.parse(_longitude.text.trim()),
    );

    ref.read(birthDataProvider.notifier).state = birthData;

    final repository = await ref.read(birthDataRepositoryProvider.future);
    await repository.save(birthData);

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('出生情報を保存しました')),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          TextFormField(
            controller: _name,
            decoration: const InputDecoration(labelText: '名前'),
          ),
          const SizedBox(height: 12),
          Row(
            children: <Widget>[
              Expanded(
                child: OutlinedButton(
                  onPressed: () async {
                    final picked = await showDatePicker(
                      context: context,
                      initialDate: _date,
                      firstDate: DateTime(1800),
                      lastDate: DateTime(2400),
                    );
                    if (picked != null) {
                      setState(() => _date = picked);
                      _checkTimeZone();
                    }
                  },
                  child: Text(
                    '${_date.year}年${_date.month}月${_date.day}日',
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton(
                  onPressed: () async {
                    final picked = await showTimePicker(
                      context: context,
                      initialTime: _time,
                    );
                    if (picked != null) {
                      setState(() => _time = picked);
                      _checkTimeZone();
                    }
                  },
                  child: Text(
                    '${_time.hour.toString().padLeft(2, '0')}:'
                    '${_time.minute.toString().padLeft(2, '0')}',
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _timeZone,
            decoration: InputDecoration(
              labelText: 'タイムゾーン（IANA ID）',
              helperText: '例: Asia/Tokyo',
              errorText: _zoneError,
            ),
            onChanged: (_) => _checkTimeZone(),
            validator: (value) =>
                (value == null || value.trim().isEmpty) ? '必須です' : null,
          ),
          if (_ambiguous)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(
                children: <Widget>[
                  const Icon(Icons.warning_amber_outlined, size: 18),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'この時刻はサマータイムの切替にかかっており、'
                      '一意に定まらない可能性があります。',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 12),
          // 一覧から選ぶと、地名・緯度・経度・タイムゾーンがまとめて入る。
          // 一覧に無い地点は下の欄へ直接入力できる（D-11）。
          OutlinedButton.icon(
            onPressed: _pickPlace,
            icon: const Icon(Icons.travel_explore_outlined),
            label: const Text('一覧から出生地を選ぶ'),
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _placeName,
            decoration: const InputDecoration(labelText: '出生地'),
          ),
          const SizedBox(height: 12),
          Row(
            children: <Widget>[
              Expanded(
                child: TextFormField(
                  controller: _latitude,
                  decoration: const InputDecoration(
                    labelText: '緯度',
                    helperText: '北が正（-90〜90）',
                  ),
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                    signed: true,
                  ),
                  validator: (value) => _validateDegrees(value, 90.0),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextFormField(
                  controller: _longitude,
                  decoration: const InputDecoration(
                    labelText: '経度',
                    helperText: '東が正（-180〜180）',
                  ),
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                    signed: true,
                  ),
                  validator: (value) => _validateDegrees(value, 180.0),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          FilledButton(
            onPressed: _save,
            child: const Text('保存してチャートを計算'),
          ),
        ],
      ),
    );
  }

  String? _validateDegrees(String? value, double limit) {
    if (value == null || value.trim().isEmpty) return '必須です';
    final parsed = double.tryParse(value.trim());
    if (parsed == null) return '数値を入力してください';
    if (parsed < -limit || parsed > limit) return '-$limit〜$limit の範囲です';
    return null;
  }
}
