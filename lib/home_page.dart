import 'dart:async';

import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';

import 'season_data.dart';
import 'solar_term_api.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final colors = SeasonColors.current();
  final today = DateUtils.dateOnly(DateTime.now());

  final noteController = TextEditingController();

  late DateTime selectedDate;
  late DateTime viewMonth;

  late DocumentReference<Map<String, dynamic>> userRef;
  late CollectionReference<Map<String, dynamic>> notesRef;

  StreamSubscription? profileSub;
  StreamSubscription? notesSub;

  final Map<String, SolarTerm> terms = {};
  final Set<int> loadedYears = {};
  final Set<int> loadingYears = {};
  final Map<int, String> yearErrors = {};

  Map<String, String> notes = {};
  Set<String> favorites = {};
  Set<String> completedMissions = {};

  bool notesReady = false;
  bool profileReady = false;
  bool editing = true;
  bool saving = false;

  int tab = 0;

  late int archiveYear;
  late String missionSeason;

  String dateKey(DateTime date) =>
      DateFormat('yyyy-MM-dd').format(date);

  String dateLabel(DateTime date) =>
      DateFormat('yyyy.MM.dd').format(date);

  @override
  void initState() {
    super.initState();

    selectedDate = today;
    viewMonth = DateTime(today.year, today.month);
    archiveYear = today.year;
    missionSeason = seasonOf(today);

    final uid = FirebaseAuth.instance.currentUser!.uid;

    userRef = FirebaseFirestore.instance
        .collection('users')
        .doc(uid);

    notesRef = userRef.collection('notes');

    loadYear(today.year);
    loadBoundaries(today.year);

    listenToFirestore();
  }

  @override
  void dispose() {
    profileSub?.cancel();
    notesSub?.cancel();
    noteController.dispose();
    super.dispose();
  }

  // =========================
  // API 데이터 관리
  // =========================

  Future<void> loadYear(
    int year, {
    bool retry = false,
  }) async {
    if (loadedYears.contains(year) ||
        loadingYears.contains(year)) {
      return;
    }

    if (yearErrors.containsKey(year) && !retry) {
      return;
    }

    setState(() {
      loadingYears.add(year);
      yearErrors.remove(year);
    });

    try {
      final result = await SolarTermApi.fetchYear(year);

      if (result.isEmpty) {
        throw Exception('조회된 절기 정보가 없습니다.');
      }

      if (!mounted) return;

      setState(() {
        for (final term in result) {
          terms[dateKey(term.date)] = term;
        }

        loadedYears.add(year);
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          yearErrors[year] = e.toString();
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          loadingYears.remove(year);
        });
      }
    }
  }

  Future<void> loadBoundaries(int year) async {
    final months = [
      DateTime(year - 1, 12),
      DateTime(year + 1, 1),
    ];

    for (final month in months) {
      try {
        final result = await SolarTermApi.fetchMonth(
          month.year,
          month.month,
        );

        if (!mounted) return;

        setState(() {
          for (final term in result) {
            terms[dateKey(term.date)] = term;
          }
        });
      } catch (_) {
        // 인접 연도 데이터 미제공 시 건너뜀
      }
    }
  }

  List<SolarTerm> get sortedTerms {
    final result = terms.values.toList();

    result.sort(
      (a, b) => a.date.compareTo(b.date),
    );

    return result;
  }

  SolarTerm? termOn(DateTime date) {
    SolarTerm? result;

    for (final term in sortedTerms) {
      if (!term.date.isAfter(date)) {
        result = term;
      } else {
        break;
      }
    }

    if (result != null &&
        date.difference(result.date).inDays > 19) {
      return null;
    }

    return result;
  }

  SolarTerm? get nextTerm {
    for (final term in sortedTerms) {
      if (term.date.isAfter(today)) {
        if (term.date.difference(today).inDays <= 19) {
          return term;
        }

        return null;
      }
    }

    return null;
  }

  SolarTerm? upcomingFavorite([String? name]) {
    for (final term in sortedTerms) {
      if (!term.date.isBefore(today) &&
          favorites.contains(term.name) &&
          (name == null || term.name == name)) {
        return term;
      }
    }

    return null;
  }

  String dDay(DateTime date) {
    final diff = date.difference(today).inDays;

    return diff == 0 ? 'D-DAY' : 'D-$diff';
  }

  // =========================
  // Firestore 데이터 관리
  // =========================

  void listenToFirestore() {
    profileSub = userRef.snapshots().listen(
      (snapshot) {
        if (!mounted) return;

        final data = snapshot.data() ?? {};

        setState(() {
          favorites = Set<String>.from(
            data['favorites'] ?? [],
          );

          completedMissions = Set<String>.from(
            data['completedMissions'] ?? [],
          );

          profileReady = true;
        });

        if (favorites.isNotEmpty) {
          loadYear(today.year + 1);
        }
      },
      onError: (Object error) {
        showMessage('회원 정보를 불러오지 못했습니다.');
      },
    );

    notesSub = notesRef.snapshots().listen(
      (snapshot) {
        if (!mounted) return;

        final loaded = <String, String>{};

        for (final doc in snapshot.docs) {
          loaded[doc.id] =
              (doc.data()['content'] ?? '').toString();
        }

        setState(() {
          notes = loaded;

          if (!notesReady || !editing) {
            noteController.text =
                notes[dateKey(selectedDate)] ?? '';

            editing = !notes.containsKey(
              dateKey(selectedDate),
            );
          }

          notesReady = true;
        });
      },
      onError: (Object error) {
        showMessage('일기 기록을 불러오지 못했습니다.');
      },
    );
  }

  void showMessage(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  Future<void> toggleFavorite(String name) async {
    if (!profileReady) return;

    try {
      await userRef.set({
        'favorites': favorites.contains(name)
            ? FieldValue.arrayRemove([name])
            : FieldValue.arrayUnion([name]),
      }, SetOptions(merge: true));
    } catch (_) {
      showMessage('관심 절기 변경에 실패했습니다.');
    }
  }

  String missionKey(SolarTerm term, int index) {
    return '${dateKey(term.date)}_$index';
  }

  Future<void> toggleMission(
    SolarTerm term,
    int index,
    bool value,
  ) async {
    if (!profileReady) return;

    final key = missionKey(term, index);

    try {
      await userRef.set({
        'completedMissions': value
            ? FieldValue.arrayUnion([key])
            : FieldValue.arrayRemove([key]),
      }, SetOptions(merge: true));
    } catch (_) {
      showMessage('미션 저장에 실패했습니다.');
    }
  }

  Future<void> saveNote() async {
    if (!notesReady || saving) return;

    final content = noteController.text.trim();

    if (content.isEmpty) return;

    final key = dateKey(selectedDate);

    setState(() => saving = true);

    try {
      await notesRef.doc(key).set({
        'date': key,
        'content': content,
        'year': selectedDate.year,
        'updatedAt': FieldValue.serverTimestamp(),
      });

      if (!mounted) return;

      setState(() {
        notes[key] = content;
        editing = false;
      });

      showMessage('기록이 저장되었습니다.');
    } catch (_) {
      showMessage('기록 저장에 실패했습니다.');
    } finally {
      if (mounted) {
        setState(() => saving = false);
      }
    }
  }

  Future<void> deleteNote() async {
    if (saving) return;

    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('기록 삭제'),
        content: const Text('이 기록을 삭제하시겠습니까?'),
        actions: [
          TextButton(
            onPressed: () =>
                Navigator.pop(context, false),
            child: const Text('취소'),
          ),

          TextButton(
            onPressed: () =>
                Navigator.pop(context, true),
            child: const Text(
              '삭제',
              style: TextStyle(color: Colors.red),
            ),
          ),
        ],
      ),
    );

    if (confirm != true || !mounted) return;

    final key = dateKey(selectedDate);

    setState(() => saving = true);

    try {
      await notesRef.doc(key).delete();

      if (!mounted) return;

      setState(() {
        notes.remove(key);
        noteController.clear();
        editing = true;
      });

      showMessage('기록이 삭제되었습니다.');
    } catch (_) {
      showMessage('삭제에 실패했습니다.');
    } finally {
      if (mounted) {
        setState(() => saving = false);
      }
    }
  }

  // =========================
  // 화면 이동 및 날짜 선택
  // =========================

  Future<bool> confirmDiscard() async {
    if (!editing || tab != 0) return true;

    final original =
        notes[dateKey(selectedDate)] ?? '';

    if (noteController.text == original) return true;

    final result = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('저장하지 않은 기록'),
        content: const Text(
          '작성 중인 내용을 저장하지 않고 이동할까요?',
        ),
        actions: [
          TextButton(
            onPressed: () =>
                Navigator.pop(context, false),
            child: const Text('취소'),
          ),

          TextButton(
            onPressed: () =>
                Navigator.pop(context, true),
            child: const Text('이동'),
          ),
        ],
      ),
    );

    return result ?? false;
  }

  Future<void> selectDate(DateTime date) async {
    if (saving) return;

    if (date == selectedDate && tab == 0) return;

    if (!await confirmDiscard() || !mounted) return;

    final selected = DateUtils.dateOnly(date);

    setState(() {
      selectedDate = selected;

      viewMonth = DateTime(
        selected.year,
        selected.month,
      );

      tab = 0;

      final key = dateKey(selected);

      noteController.text = notes[key] ?? '';
      editing = !notes.containsKey(key);
    });

    loadYear(selected.year);
    loadBoundaries(selected.year);
  }

  void changeMonth(int offset) {
    selectDate(
      DateTime(
        viewMonth.year,
        viewMonth.month + offset,
        1,
      ),
    );
  }

  Future<void> switchTab(int value) async {
    if (value == tab || saving) return;

    if (!await confirmDiscard() || !mounted) return;

    setState(() {
      final key = dateKey(selectedDate);

      noteController.text = notes[key] ?? '';
      editing = !notes.containsKey(key);

      tab = value;
    });
  }

  Future<void> logout() async {
    if (saving) return;

    if (await confirmDiscard()) {
      await FirebaseAuth.instance.signOut();
    }
  }

  // =========================
  // 공통 UI
  // =========================

  Widget panel(
    Widget child, {
    double padding = 24,
  }) {
    return Container(
      padding: EdgeInsets.all(padding),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: colors.light,
        ),
      ),
      child: child,
    );
  }

  Widget heading(
    String text, {
    double size = 22,
  }) {
    return Text(
      text,
      style: TextStyle(
        fontSize: size,
        fontWeight: FontWeight.bold,
        color: colors.dark,
      ),
    );
  }

  Widget navButton(String label, int index) {
    return TextButton(
      onPressed: () => switchTab(index),
      child: Text(
        label,
        style: TextStyle(
          color: tab == index
              ? colors.dark
              : Colors.grey.shade700,
          fontWeight: tab == index
              ? FontWeight.bold
              : FontWeight.normal,
        ),
      ),
    );
  }

  // =========================
  // 상단 헤더
  // =========================

  Widget header() {
    final logo = TextButton(
      onPressed: () => switchTab(0),
      style: TextButton.styleFrom(
        padding: EdgeInsets.zero,
        minimumSize: Size.zero,
        tapTargetSize:
            MaterialTapTargetSize.shrinkWrap,
      ),
      child: heading(
        '스물네:조각',
        size: 30,
      ),
    );

    final menu = Wrap(
      alignment: WrapAlignment.end,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 4,
      children: [
        navButton('캘린더', 0),
        navButton('계절 미션', 1),
        navButton('나의 기록', 2),

        const SizedBox(width: 12),

        TextButton(
          onPressed: logout,
          child: const Text('로그아웃'),
        ),
      ],
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth >= 720) {
          return Row(
            mainAxisAlignment:
                MainAxisAlignment.spaceBetween,
            crossAxisAlignment:
                CrossAxisAlignment.center,
            children: [
              logo,
              menu,
            ],
          );
        }

        return Column(
          crossAxisAlignment:
              CrossAxisAlignment.start,
          children: [
            logo,

            const SizedBox(height: 12),

            Align(
              alignment: Alignment.centerRight,
              child: menu,
            ),
          ],
        );
      },
    );
  }

  // =========================
  // 현재 절기 및 D-Day
  // =========================

  Widget summaryItem(
    String label,
    String value,
  ) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 13,
            color: Colors.grey.shade700,
          ),
        ),

        const SizedBox(width: 10),

        Text(
          value,
          style: TextStyle(
            color: colors.dark,
            fontWeight: FontWeight.bold,
            fontSize: 16,
          ),
        ),
      ],
    );
  }

  Widget summaryBar() {
    final current = termOn(today);
    final next = nextTerm;
    final interest = upcomingFavorite();

    return Align(
      alignment: Alignment.centerLeft,
      child: Wrap(
        alignment: WrapAlignment.start,
        crossAxisAlignment:
            WrapCrossAlignment.center,
        spacing: 24,
        runSpacing: 12,
        children: [
          summaryItem(
            '현재 절기',
            current?.name ??
                (yearErrors.containsKey(today.year)
                    ? '조회 실패'
                    : '조회 중'),
          ),

          summaryItem(
            '다음 절기',
            next == null
                ? '-'
                : '${next.name} ${dDay(next.date)}',
          ),

          summaryItem(
            '관심 절기',
            interest == null
                ? (favorites.isEmpty
                    ? '미등록'
                    : '일정 미확인')
                : '${interest.name} ${dDay(interest.date)}',
          ),
        ],
      ),
    );
  }

  // =========================
  // 캘린더 날짜 디자인
  // =========================

  Widget calendarCell(DateTime date) {
    final key = dateKey(date);

    final current = termOn(today);
    final next = nextTerm;

    final isToday = date == today;
    final isSelected = date == selectedDate;
    final isNext = next?.date == date;

    final isCurrentPeriod = current != null &&
        next != null &&
        !date.isBefore(current.date) &&
        date.isBefore(next.date);

    Color background = Colors.white;
    Color textColor = Colors.black87;
    Color termColor = colors.dark;
    Color dotColor = colors.dark;

    Border? cellBorder;

    // 현재 절기 기간
    if (isCurrentPeriod) {
      background = colors.main;
      termColor = Colors.black87;
    }

    // 다음 절기 날짜
    if (isNext) {
      background = colors.light;
    }

    // 주말 글자 색상
    if (date.weekday == DateTime.sunday) {
      textColor = const Color(0xFFB76D6D);
    } else if (date.weekday == DateTime.saturday) {
      textColor = const Color(0xFF6489AD);
    }

    // 선택한 날짜
    if (isSelected && !isToday) {
      background = colors.dark;
      textColor = Colors.white;
      termColor = Colors.white;
      dotColor = Colors.white;
    }

    // 오늘 날짜: 흰색 배경과 대표색 테두리
    if (isToday) {
      background = Colors.white;
      textColor = colors.dark;
      termColor = colors.dark;
      dotColor = colors.dark;

      cellBorder = Border.all(
        color: colors.main,
        width: 2.5,
      );
    }

    return Material(
      color: background,
      borderRadius: BorderRadius.circular(6),
      child: InkWell(
        borderRadius: BorderRadius.circular(6),
        onTap: saving
            ? null
            : () => selectDate(date),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(6),
            border: cellBorder,
          ),
          child: Column(
            mainAxisAlignment:
                MainAxisAlignment.center,
            children: [
              Text(
                '${date.day}',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: isToday || isSelected
                      ? FontWeight.bold
                      : FontWeight.normal,
                  color: textColor,
                ),
              ),

              if (terms.containsKey(key))
                Text(
                  terms[key]!.name,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                    color: termColor,
                  ),
                ),

              if (notes.containsKey(key))
                Container(
                  margin: const EdgeInsets.only(top: 4),
                  width: 5,
                  height: 5,
                  decoration: BoxDecoration(
                    color: dotColor,
                    shape: BoxShape.circle,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget legend(
    String label,
    Color color, {
    bool outline = false,
  }) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(
            color: outline
                ? Colors.white
                : color,
            borderRadius: BorderRadius.circular(2),
            border: Border.all(
              color: color,
              width: outline ? 1.5 : 1,
            ),
          ),
        ),

        const SizedBox(width: 5),

        Text(
          label,
          style: const TextStyle(fontSize: 11),
        ),
      ],
    );
  }

  Widget calendar() {
    final first = DateTime(
      viewMonth.year,
      viewMonth.month,
      1,
    );

    final days = DateTime(
      viewMonth.year,
      viewMonth.month + 1,
      0,
    ).day;

    final offset = first.weekday % 7;
    final count = ((offset + days + 6) ~/ 7) * 7;

    return panel(
      Column(
        crossAxisAlignment:
            CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              heading(
                '${viewMonth.year}. '
                '${viewMonth.month.toString().padLeft(2, '0')}',
              ),

              const Spacer(),

              TextButton(
                onPressed: () => selectDate(today),
                child: const Text('오늘'),
              ),

              IconButton(
                onPressed: () => changeMonth(-1),
                icon: const Icon(Icons.chevron_left),
              ),

              IconButton(
                onPressed: () => changeMonth(1),
                icon: const Icon(Icons.chevron_right),
              ),
            ],
          ),

          if (loadingYears.contains(viewMonth.year))
            const LinearProgressIndicator(),

          if (yearErrors.containsKey(viewMonth.year))
            Row(
              children: [
                const Expanded(
                  child: Text(
                    '절기 조회에 실패했습니다.',
                    style: TextStyle(
                      color: Colors.red,
                    ),
                  ),
                ),

                TextButton(
                  onPressed: () => loadYear(
                    viewMonth.year,
                    retry: true,
                  ),
                  child: const Text('재시도'),
                ),
              ],
            ),

          const SizedBox(height: 18),

          Row(
            children: [
              '일',
              '월',
              '화',
              '수',
              '목',
              '금',
              '토',
            ].map(
              (day) => Expanded(
                child: Center(
                  child: Text(
                    day,
                    style: TextStyle(
                      fontSize: 13,
                      color: day == '일'
                          ? const Color(0xFFB76D6D)
                          : day == '토'
                              ? const Color(0xFF6489AD)
                              : Colors.grey.shade700,
                    ),
                  ),
                ),
              ),
            ).toList(),
          ),

          const SizedBox(height: 10),

          GridView.builder(
            shrinkWrap: true,
            physics:
                const NeverScrollableScrollPhysics(),
            itemCount: count,
            gridDelegate:
                const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 7,
              mainAxisExtent: 65,
              mainAxisSpacing: 4,
              crossAxisSpacing: 4,
            ),
            itemBuilder: (context, index) {
              final day = index - offset + 1;

              if (day < 1 || day > days) {
                return const SizedBox();
              }

              final date = DateTime(
                viewMonth.year,
                viewMonth.month,
                day,
              );

              return calendarCell(date);
            },
          ),

          const SizedBox(height: 16),

          // 캘린더 범례
          Wrap(
            spacing: 14,
            runSpacing: 8,
            children: [
              legend(
                '오늘',
                colors.main,
                outline: true,
              ),

              legend(
                '현재 절기',
                colors.main,
              ),

              legend(
                '선택 날짜',
                colors.dark,
              ),

              legend(
                '다음 절기',
                colors.light,
              ),

              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 5,
                    height: 5,
                    decoration: BoxDecoration(
                      color: colors.dark,
                      shape: BoxShape.circle,
                    ),
                  ),

                  const SizedBox(width: 5),

                  const Text(
                    '기록 있음',
                    style: TextStyle(fontSize: 11),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
      padding: 18,
    );
  }

  // =========================
  // 절기 상세 및 계절 미션
  // =========================

  Widget missionCheck(
    SolarTerm term,
    int index,
    String mission,
  ) {
    final checked = completedMissions.contains(
      missionKey(term, index),
    );

    return CheckboxListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      controlAffinity:
          ListTileControlAffinity.leading,
      activeColor: colors.dark,
      value: checked,
      onChanged: profileReady
          ? (value) => toggleMission(
                term,
                index,
                value ?? false,
              )
          : null,
      title: Text(
        mission,
        style: TextStyle(
          fontSize: 13,
          decoration: checked
              ? TextDecoration.lineThrough
              : null,
        ),
      ),
    );
  }

  Widget termPanel() {
    final term = termOn(selectedDate);

    if (term == null) {
      return panel(
        const Text(
          '절기 정보를 불러오는 중이거나 제공된 정보가 없습니다.',
        ),
      );
    }

    final detail = termDetails[term.name];

    return panel(
      Column(
        crossAxisAlignment:
            CrossAxisAlignment.start,
        children: [
          Text(
            '${dateLabel(term.date)} · '
            '${detail?.season ?? seasonOf(term.date)}',
            style: TextStyle(
              color: Colors.grey.shade600,
              fontSize: 12,
            ),
          ),

          const SizedBox(height: 12),

          Row(
            children: [
              Expanded(
                child: heading(
                  '${term.name} ${detail?.hanja ?? ''}',
                  size: 26,
                ),
              ),

              IconButton(
                tooltip: '관심 절기',
                onPressed: profileReady
                    ? () => toggleFavorite(term.name)
                    : null,
                icon: Icon(
                  favorites.contains(term.name)
                      ? Icons.favorite
                      : Icons.favorite_border,
                  color: colors.dark,
                ),
              ),
            ],
          ),

          const SizedBox(height: 12),

          Text(
            detail?.description ?? '절기 정보',
            style: const TextStyle(
              fontSize: 14,
              height: 1.8,
            ),
          ),

          const SizedBox(height: 20),

          Divider(color: colors.light),

          const SizedBox(height: 12),

          heading('계절 미션', size: 17),

          const SizedBox(height: 8),

          if (detail != null)
            ...List.generate(
              detail.missions.length,
              (index) => missionCheck(
                term,
                index,
                detail.missions[index],
              ),
            ),
        ],
      ),
    );
  }

  // =========================
  // 일기 작성 및 조회
  // =========================

  Widget recordPanel() {
    final term = termOn(selectedDate);

    return panel(
      Column(
        crossAxisAlignment:
            CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: heading(
                  '${selectedDate.month}월 '
                  '${selectedDate.day}일의 기록',
                  size: 20,
                ),
              ),

              Text(
                term?.name ?? '',
                style: TextStyle(
                  color: colors.dark,
                ),
              ),
            ],
          ),

          const SizedBox(height: 18),

          if (!notesReady)
            const Center(
              child: CircularProgressIndicator(),
            )
          else if (editing) ...[
            TextField(
              controller: noteController,
              minLines: 5,
              maxLines: 10,
              maxLength: 5000,
              enabled: !saving,
              decoration: InputDecoration(
                border: OutlineInputBorder(
                  borderRadius:
                      BorderRadius.circular(8),
                  borderSide: BorderSide(
                    color: colors.light,
                  ),
                ),
              ),
            ),

            const SizedBox(height: 12),

            Align(
              alignment: Alignment.centerRight,
              child: FilledButton(
                onPressed: saving
                    ? null
                    : saveNote,
                child: const Text('저장'),
              ),
            ),
          ] else ...[
            Container(
              constraints: const BoxConstraints(
                minHeight: 140,
              ),
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: colors.background,
                borderRadius: BorderRadius.circular(8),
              ),
              child: SelectableText(
                notes[dateKey(selectedDate)] ?? '',
                style: const TextStyle(height: 1.8),
              ),
            ),

            const SizedBox(height: 12),

            Row(
              mainAxisAlignment:
                  MainAxisAlignment.end,
              children: [
                // 테두리 없는 삭제 버튼
                TextButton(
                  onPressed: saving
                      ? null
                      : deleteNote,
                  style: TextButton.styleFrom(
                    foregroundColor: Colors.red,
                  ),
                  child: const Text('삭제'),
                ),

                const SizedBox(width: 10),

                FilledButton(
                  onPressed: saving
                      ? null
                      : () {
                          setState(() {
                            noteController.text =
                                notes[dateKey(selectedDate)]
                                    ?? '';

                            editing = true;
                          });
                        },
                  child: const Text('수정'),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  // =========================
  // 캘린더 메인 페이지
  // =========================

  Widget calendarPage() {
    return Column(
      children: [
        summaryBar(),

        const SizedBox(height: 28),

        LayoutBuilder(
          builder: (context, constraints) {
            if (constraints.maxWidth >= 800) {
              return Row(
                crossAxisAlignment:
                    CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: 3,
                    child: calendar(),
                  ),

                  const SizedBox(width: 20),

                  Expanded(
                    flex: 2,
                    child: termPanel(),
                  ),
                ],
              );
            }

            return Column(
              children: [
                calendar(),

                const SizedBox(height: 20),

                termPanel(),
              ],
            );
          },
        ),

        const SizedBox(height: 20),

        recordPanel(),
      ],
    );
  }

  // =========================
  // 계절 미션 페이지
  // =========================

  Widget missionsPage() {
    final filtered = sortedTerms.where((term) {
      return term.date.year == today.year &&
          termDetails[term.name]?.season ==
              missionSeason;
    }).toList();

    int total = 0;
    int completed = 0;

    for (final term in filtered) {
      final missions =
          termDetails[term.name]?.missions ?? [];

      total += missions.length;

      for (int i = 0; i < missions.length; i++) {
        if (completedMissions.contains(
          missionKey(term, i),
        )) {
          completed++;
        }
      }
    }

    return Column(
      crossAxisAlignment:
          CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            heading('계절 미션'),

            const Spacer(),

            DropdownButton<String>(
              value: missionSeason,
              items: ['봄', '여름', '가을', '겨울']
                  .map(
                    (season) => DropdownMenuItem(
                      value: season,
                      child: Text(season),
                    ),
                  )
                  .toList(),
              onChanged: (value) {
                if (value != null) {
                  setState(() {
                    missionSeason = value;
                  });
                }
              },
            ),
          ],
        ),

        const SizedBox(height: 16),

        panel(
          Column(
            crossAxisAlignment:
                CrossAxisAlignment.start,
            children: [
              heading(
                '${today.year}년 $missionSeason 미션',
                size: 18,
              ),

              const SizedBox(height: 12),

              Text('$completed / $total 완료'),

              const SizedBox(height: 12),

              LinearProgressIndicator(
                value: total == 0
                    ? 0
                    : completed / total,
                backgroundColor: colors.light,
                color: colors.dark,
                minHeight: 8,
              ),
            ],
          ),
        ),

        const SizedBox(height: 20),

        if (filtered.isEmpty)
          const Text('조회된 계절 미션이 없습니다.'),

        ...filtered.map((term) {
          final detail = termDetails[term.name]!;

          return Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: panel(
              Column(
                crossAxisAlignment:
                    CrossAxisAlignment.start,
                children: [
                  heading(
                    '${term.name} ${detail.hanja}',
                    size: 18,
                  ),

                  Text(dateLabel(term.date)),

                  const SizedBox(height: 8),

                  ...List.generate(
                    detail.missions.length,
                    (i) => missionCheck(
                      term,
                      i,
                      detail.missions[i],
                    ),
                  ),
                ],
              ),
            ),
          );
        }),
      ],
    );
  }

  // =========================
  // 나의 기록 페이지
  // =========================

  Widget archivePage() {
    final availableYears = <int>{
      today.year,
      ...notes.keys.map(
        (key) => DateTime.parse(key).year,
      ),
    }.toList()
      ..sort((a, b) => b.compareTo(a));

    final displayedYear =
        availableYears.contains(archiveYear)
            ? archiveYear
            : today.year;

    final yearNotes = notes.entries.where((entry) {
      return DateTime.parse(entry.key).year ==
          displayedYear;
    }).toList()
      ..sort((a, b) => b.key.compareTo(a.key));

    int seasonCount(String season) {
      return yearNotes.where((entry) {
        return seasonOf(DateTime.parse(entry.key)) ==
            season;
      }).length;
    }

    return Column(
      crossAxisAlignment:
          CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            heading('나의 기록'),

            const Spacer(),

            DropdownButton<int>(
              value: displayedYear,
              items: availableYears.map((year) {
                return DropdownMenuItem(
                  value: year,
                  child: Text('$year년'),
                );
              }).toList(),
              onChanged: (value) {
                if (value != null) {
                  setState(() {
                    archiveYear = value;
                  });
                }
              },
            ),
          ],
        ),

        const SizedBox(height: 16),

        // 계절별 기록 통계
        panel(
          Column(
            crossAxisAlignment:
                CrossAxisAlignment.start,
            children: [
              heading(
                '계절별 기록 통계',
                size: 18,
              ),

              const SizedBox(height: 6),

              Text(
                '전체 ${yearNotes.length}개의 기록',
              ),

              const SizedBox(height: 20),

              Row(
                children: ['봄', '여름', '가을', '겨울']
                    .map(
                      (season) => Expanded(
                        child: Column(
                          children: [
                            Text(season),

                            const SizedBox(height: 8),

                            heading(
                              '${seasonCount(season)}',
                              size: 24,
                            ),
                          ],
                        ),
                      ),
                    )
                    .toList(),
              ),
            ],
          ),
        ),

        const SizedBox(height: 20),

        // 관심 절기
        panel(
          Column(
            crossAxisAlignment:
                CrossAxisAlignment.start,
            children: [
              heading('관심 절기', size: 18),

              const SizedBox(height: 12),

              if (favorites.isEmpty)
                const Text('관심 절기가 없습니다.'),

              ...favorites.map((name) {
                final next = upcomingFavorite(name);

                return ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(name),
                  subtitle: Text(
                    next == null
                        ? '다가오는 일정 미확인'
                        : '${dateLabel(next.date)} · '
                            '${dDay(next.date)}',
                  ),
                  trailing: IconButton(
                    onPressed: () =>
                        toggleFavorite(name),
                    icon: Icon(
                      Icons.favorite,
                      color: colors.dark,
                    ),
                  ),
                );
              }),
            ],
          ),
        ),

        const SizedBox(height: 24),

        heading(
          '$displayedYear년 기록',
          size: 18,
        ),

        const SizedBox(height: 12),

        if (yearNotes.isEmpty)
          panel(
            const Text('작성한 기록이 없습니다.'),
          ),

        ...yearNotes.map((entry) {
          final date = DateTime.parse(entry.key);

          return Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: panel(
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  dateLabel(date),
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: colors.dark,
                  ),
                ),
                subtitle: Padding(
                  padding: const EdgeInsets.only(
                    top: 8,
                  ),
                  child: Text(
                    entry.value,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                trailing: const Icon(
                  Icons.chevron_right,
                ),
                onTap: () => selectDate(date),
              ),
              padding: 16,
            ),
          );
        }),
      ],
    );
  }

  // =========================
  // 메인 레이아웃
  // =========================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: colors.background,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(
            horizontal: 24,
            vertical: 24,
          ),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: 1200,
              ),
              child: Column(
                crossAxisAlignment:
                    CrossAxisAlignment.stretch,
                children: [
                  header(),

                  // 제목과 D-Day 영역 사이 여백
                  const SizedBox(height: 16),

                  if (tab == 0)
                    calendarPage()
                  else if (tab == 1)
                    missionsPage()
                  else
                    archivePage(),

                  const SizedBox(height: 36),

                  Text(
                    '© 스물네:조각',
                    textAlign: TextAlign.right,
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.grey.shade600,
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