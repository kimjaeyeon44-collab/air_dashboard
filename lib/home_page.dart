import 'dart:math';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'air_api.dart';

const sidos = [
  '전국', '서울', '부산', '대구', '인천', '광주', '대전', '울산', '경기',
  '강원', '충북', '충남', '전북', '전남', '경북', '경남', '제주', '세종',
];
const ink = Color(0xFF172B4D);
const subInk = Color(0xFF5A6B85);

typedef Fav = QueryDocumentSnapshot<Map<String, dynamic>>;

// ---------- 등급 계산 ----------
int? gradeOf(num? value, List<num> limits) {
  if (value == null) return null;
  for (var i = 0; i < limits.length; i++) {
    if (value <= limits[i]) return i + 1;
  }
  return 4;
}

int? worstOf(List<int?> grades) {
  final valid = grades.whereType<int>();
  return valid.isEmpty ? null : valid.reduce(max);
}

extension AirGrade on Air {
  int? get pm10Grade => gradeOf(pm10, [30, 80, 150]);
  int? get pm25Grade => gradeOf(pm25, [15, 35, 75]);
  int? get o3Grade => gradeOf(o3, [0.03, 0.09, 0.15]);
  int? get dustGrade => worstOf([pm10Grade, pm25Grade]);
  int? get worstGrade => worstOf([pm10Grade, pm25Grade, o3Grade]);
  int? get totalGrade => grade ?? worstGrade;
}

(String, Color, IconData) levelOf(int? grade) => switch (grade) {
      1 => ('좋음', const Color(0xFF1565C0), Icons.sentiment_very_satisfied),
      2 => ('보통', const Color(0xFF2E7D32), Icons.sentiment_satisfied),
      3 => ('나쁨', const Color(0xFFBF4D00), Icons.sentiment_dissatisfied),
      4 => (
          '매우나쁨',
          const Color(0xFFC62828),
          Icons.sentiment_very_dissatisfied
        ),
      _ => ('정보없음', const Color(0xFF546E7A), Icons.help_outline),
    };

BoxDecoration whiteBox() => BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: const Color(0xFFE1E7F0)),
    );

// ---------- 화면 ----------
class HomePage extends StatefulWidget {
  const HomePage({super.key});
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final uid = FirebaseAuth.instance.currentUser!.uid;
  late final userDoc =
      FirebaseFirestore.instance.collection('users').doc(uid);
  late final favCol = userDoc.collection('favorites');
  late final userStream = userDoc.snapshots();
  late final favStream = favCol.snapshots();
  late Future<List<Air>> airFuture = fetchAir();

  int tab = 0;
  String sido = '서울';
  String query = '';
  String sort = '이름순';
  int? gradeFilter;

  void refresh() {
    setState(() {
      airFuture = fetchAir();
    });
  }

  void showMessage(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> save(Future<void> Function() action, String done) async {
    try {
      await action();
      showMessage(done);
    } catch (e) {
      showMessage('저장 실패: $e');
    }
  }

  Future<void> setHome(Air a) => save(
        () => userDoc.set({'home': a.id}, SetOptions(merge: true)),
        '${a.station}을(를) 우리 동네로 설정했습니다.',
      );
  Future<void> clearHome() => save(
        () => userDoc.update({'home': FieldValue.delete()}),
        '우리 동네 설정을 해제했습니다.',
      );
      
  Future<void> addFav(Air a) => save(
        () => favCol.doc(a.id).set({
          'sido': a.sido,
          'station': a.station,
          'memo': '',
          'rating': 0,
          'createdAt': FieldValue.serverTimestamp(),
        }),
        '즐겨찾기에 추가했습니다.',
      );

  Future<void> removeFav(String id) =>
      save(() => favCol.doc(id).delete(), '즐겨찾기에서 삭제했습니다.');

  Future<void> editFav(Fav fav) async {
    final data = fav.data();
    String memo = data['memo'] ?? '';
    int rating = data['rating'] ?? 0;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialog) => AlertDialog(
          title: Text('${data['station']} 메모·별점'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (var i = 1; i <= 5; i++)
                    IconButton(
                      onPressed: () => setDialog(() => rating = i),
                      icon: Icon(i <= rating ? Icons.star : Icons.star_border,
                          color: Colors.amber.shade700),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              TextFormField(
                initialValue: memo,
                maxLength: 50,
                onChanged: (v) => memo = v,
                decoration: const InputDecoration(
                    labelText: '한줄메모', border: OutlineInputBorder()),
              ),
            ],
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('취소')),
            FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('저장')),
          ],
        ),
      ),
    );
    if (ok == true) {
      await save(
        () => fav.reference.update({'memo': memo.trim(), 'rating': rating}),
        '저장했습니다.',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF3F6FB),
      appBar: AppBar(
        backgroundColor: Colors.white,
        foregroundColor: ink,
        title: Text(tab == 0 ? '우리 동네 대기질' : '마이페이지',
            style: const TextStyle(fontWeight: FontWeight.bold)),
        actions: [
          IconButton(
              tooltip: '새로고침',
              onPressed: refresh,
              icon: const Icon(Icons.refresh)),
          IconButton(
              tooltip: '로그아웃',
              onPressed: () => FirebaseAuth.instance.signOut(),
              icon: const Icon(Icons.logout)),
          const SizedBox(width: 8),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1080),
          child: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
            stream: userStream,
            builder: (context, userSnap) {
              return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                stream: favStream,
                builder: (context, favSnap) {
                  if (favSnap.hasError) {
                    return Center(
                        child: Text('Firestore 오류: ${favSnap.error}'));
                  }
                  return FutureBuilder<List<Air>>(
                    future: airFuture,
                    builder: (context, airSnap) {
                      if (airSnap.connectionState != ConnectionState.done) {
                        return const Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              CircularProgressIndicator(),
                              SizedBox(height: 16),
                              Text('전국 측정소 정보를 불러오는 중입니다'),
                            ],
                          ),
                        );
                      }
                      if (airSnap.hasError) {
                        return Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text('데이터를 불러오지 못했습니다.\n${airSnap.error}',
                                  textAlign: TextAlign.center),
                              const SizedBox(height: 16),
                              FilledButton(
                                  onPressed: refresh,
                                  child: const Text('다시 시도')),
                            ],
                          ),
                        );
                      }
                      final user = userSnap.data?.data() ?? {};
                      final favs = favSnap.data?.docs ?? <Fav>[];
                      return tab == 0
                          ? dashboard(airSnap.data!, favs, user)
                          : myPage(airSnap.data!, favs, user);
                    },
                  );
                },
              );
            },
          ),
        ),
      ),
      bottomNavigationBar: NavigationBar(
        backgroundColor: Colors.white,
        selectedIndex: tab,
        onDestinationSelected: (i) => setState(() => tab = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.dashboard), label: '대시보드'),
          NavigationDestination(icon: Icon(Icons.person), label: '마이페이지'),
        ],
      ),
    );
  }

  // ---------- 대시보드 ----------
  Widget dashboard(List<Air> all, List<Fav> favs, Map<String, dynamic> user) {
    final favIds = favs.map((f) => f.id).toSet();
    final homeId = user['home'];
    Air? home;
    for (final a in all) {
      if (a.id == homeId) home = a;
    }

    final region =
        all.where((a) => sido == '전국' || a.sido == sido).toList();
        final list = region
        .where((a) =>
            a.station.contains(query) &&
            (gradeFilter == null || a.totalGrade == gradeFilter))
        .toList();
    list.sort((a, b) => switch (sort) {
          '미세먼지 높은순' => (b.pm10 ?? -1).compareTo(a.pm10 ?? -1),
          '초미세먼지 높은순' => (b.pm25 ?? -1).compareTo(a.pm25 ?? -1),
          _ => a.station.compareTo(b.station),
        });

    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.all(16),
          sliver: SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (home == null)
                  emptyHome(homeId != null)
                else ...[
                  HomeHero(air: home),
                  sectionTitle('오늘의 생활 가이드'),
                  LifeGuide(air: home),
                ],
                sectionTitle('지역별 측정소'),
                filters(),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                                       for (final g in [1, 2, 3, 4])
                      FilterChip(
                        label: Text(
                          '${levelOf(g).$1} ${region.where((a) => a.totalGrade == g).length}곳',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            color: gradeFilter == g
                                ? Colors.white
                                : levelOf(g).$2,
                          ),
                        ),
                        selected: gradeFilter == g,
                        selectedColor: levelOf(g).$2,
                        backgroundColor: Colors.white,
                        checkmarkColor: Colors.white,
                        onSelected: (on) =>
                            setState(() => gradeFilter = on ? g : null),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
        if (list.isEmpty)
          const SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.all(40),
              child: Center(child: Text('검색 결과가 없습니다.')),
            ),
          )
        else
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            sliver: SliverGrid.builder(
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 400,
                mainAxisExtent: 220,
                crossAxisSpacing: 12,
                mainAxisSpacing: 12,
              ),
              itemCount: list.length,
              itemBuilder: (context, i) {
                final a = list[i];
                final isFav = favIds.contains(a.id);
                final isHome = a.id == homeId;
                return StationCard(
                  sido: a.sido,
                  station: a.station,
                  air: a,
                  actions: [
                    IconButton(
                      tooltip: isHome ? '우리 동네 해제' : '우리 동네로 설정',
                      onPressed: () => isHome ? clearHome() : setHome(a),
                      icon: Icon(isHome ? Icons.home : Icons.home_outlined,
                          color: isHome ? Colors.teal : subInk),
                    ),
                    IconButton(
                      tooltip: isFav ? '즐겨찾기 삭제' : '즐겨찾기 추가',
                      onPressed: () => isFav ? removeFav(a.id) : addFav(a),
                      icon: Icon(
                          isFav ? Icons.favorite : Icons.favorite_border,
                          color: isFav ? Colors.pink : subInk),
                    ),
                  ],
                );
              },
            ),
          ),
        const SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text('출처: 한국환경공단 에어코리아 · 실시간 자료는 확정 전 수치입니다.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, color: subInk)),
          ),
        ),
      ],
    );
  }

  Widget emptyHome(bool missing) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(24),
        decoration: whiteBox(),
        child: Row(
          children: [
            const Icon(Icons.home_outlined, size: 40, color: Colors.teal),
            const SizedBox(width: 16),
            Expanded(
              child: Text(
                missing
                    ? '우리 동네 측정소의 자료가 지금은 없습니다. 다른 측정소를 선택해 보세요.'
                    : '아래 측정소 카드에서 집 아이콘을 눌러 우리 동네를 설정하세요.',
                style: const TextStyle(fontSize: 16, color: ink),
              ),
            ),
          ],
        ),
      );

  Widget sectionTitle(String text) => Padding(
        padding: const EdgeInsets.only(top: 28, bottom: 12),
        child: Text(text,
            style: const TextStyle(
                fontSize: 20, fontWeight: FontWeight.bold, color: ink)),
      );

  Widget dropdown(
          String value, List<String> items, ValueChanged<String> onChanged) =>
      Container(
        height: 48,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: whiteBox(),
        child: DropdownButtonHideUnderline(
          child: DropdownButton<String>(
            value: value,
            items: [
              for (final s in items) DropdownMenuItem(value: s, child: Text(s)),
            ],
            onChanged: (v) => onChanged(v!),
          ),
        ),
      );

  Widget filters() => Wrap(
        spacing: 10,
        runSpacing: 10,
        children: [
          dropdown(sido, sidos, (v) => setState(() => sido = v)),
          dropdown(sort, const ['이름순', '미세먼지 높은순', '초미세먼지 높은순'],
              (v) => setState(() => sort = v)),
          Container(
            width: 260,
            height: 48,
            decoration: whiteBox(),
            child: TextFormField(
              initialValue: query,
              onChanged: (v) => setState(() => query = v.trim()),
              textAlignVertical: TextAlignVertical.center,
              decoration: const InputDecoration(
                hintText: '측정소 검색 (예: 종로구)',
                prefixIcon: Icon(Icons.search),
                border: InputBorder.none,
              ),
            ),
          ),
        ],
      );

  // ---------- 마이페이지 ----------
  Widget myPage(List<Air> all, List<Fav> favs, Map<String, dynamic> user) {
    final byId = {for (final a in all) a.id: a};
    final home = byId[user['home']];
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Container(
          padding: const EdgeInsets.all(20),
          decoration: whiteBox(),
          child: Row(
            children: [
              const CircleAvatar(radius: 28, child: Icon(Icons.person)),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${user['name'] ?? ''}님',
                        style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                            color: ink)),
                    Text('${user['email'] ?? ''}',
                        style: const TextStyle(color: subInk)),
                                        Text(
                        '우리 동네: ${home == null ? '미설정' : '${home.sido} ${home.station}'}',
                        style: const TextStyle(color: subInk)),
                    if (user['home'] != null) ...[
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        onPressed: clearHome,
                        icon: const Icon(Icons.close, size: 18),
                        label: const Text('우리 동네 해제'),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
        sectionTitle('즐겨찾기 ${favs.length}곳'),
        if (favs.isEmpty)
          Container(
            padding: const EdgeInsets.all(40),
            decoration: whiteBox(),
            child: const Center(child: Text('대시보드에서 하트를 눌러 추가하세요.')),
          ),
        for (final f in favs)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: StationCard(
              sido: '${f.data()['sido']}',
              station: '${f.data()['station']}',
              air: byId[f.id],
              rating: f.data()['rating'] ?? 0,
              memo: f.data()['memo'] ?? '',
              actions: [
                IconButton(
                    tooltip: '메모·별점 수정',
                    onPressed: () => editFav(f),
                    icon: const Icon(Icons.edit_outlined)),
                IconButton(
                    tooltip: '삭제',
                    onPressed: () => removeFav(f.id),
                    icon: const Icon(Icons.delete_outline)),
              ],
            ),
          ),
      ],
    );
  }
}

// ---------- 우리 동네 ----------
class HomeHero extends StatelessWidget {
  final Air air;
  const HomeHero({super.key, required this.air});

  @override
  Widget build(BuildContext context) {
    final (label, color, icon) = levelOf(air.totalGrade);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(20),
      ),
      child: DefaultTextStyle.merge(
        style: const TextStyle(color: Colors.white),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('우리 동네 · ${air.sido} ${air.station}',
                style: const TextStyle(fontSize: 16)),
            const SizedBox(height: 12),
            Row(
              children: [
                Icon(icon, size: 64, color: Colors.white),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(label,
                          style: const TextStyle(
                              fontSize: 36, fontWeight: FontWeight.bold)),
                      Text('통합대기환경지수 ${air.khai ?? '-'}'),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            Wrap(
              spacing: 32,
              runSpacing: 12,
              children: [
                heroValue('미세먼지', air.pm10, '㎍/㎥'),
                heroValue('초미세먼지', air.pm25, '㎍/㎥'),
                heroValue('오존', air.o3, 'ppm'),
              ],
            ),
            const SizedBox(height: 16),
            Text('${air.time} 측정', style: const TextStyle(fontSize: 13)),
          ],
        ),
      ),
    );
  }

  Widget heroValue(String name, num? value, String unit) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(name, style: const TextStyle(fontSize: 13)),
          Text('${value ?? '-'} $unit',
              style:
                  const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
        ],
      );
}

// ---------- 생활 가이드 ----------
class LifeGuide extends StatelessWidget {
  final Air air;
  const LifeGuide({super.key, required this.air});

  String pick(int? grade, List<String> texts) =>
      grade == null ? '측정 정보가 없습니다' : texts[grade - 1];

  @override
  Widget build(BuildContext context) {
    final dust = air.dustGrade;
    final worst = air.worstGrade;
    final guides = [
      (
        Icons.masks,
        '마스크',
        dust,
        pick(dust, ['필요 없어요', '민감하다면 챙기세요', '보건용 마스크 권장', '외출 시 꼭 착용하세요'])
      ),
      (
        Icons.window,
        '환기',
        dust,
        pick(dust, ['마음껏 환기하세요', '환기해도 괜찮아요', '짧게만 환기하세요', '환기를 줄이세요'])
      ),
      (
        Icons.directions_run,
        '야외활동',
        worst,
        pick(worst, ['활동하기 좋아요', '무난해요', '무리한 활동을 줄이세요', '실내 활동을 권장해요'])
      ),
      (
        Icons.family_restroom,
        '민감군',
        worst,
        pick(worst, ['걱정 없어요', '몸 상태를 살피세요', '외출을 줄이세요', '가급적 실내에 머무세요'])
      ),
    ];
    return LayoutBuilder(
      builder: (context, box) {
        final columns = box.maxWidth >= 700 ? 4 : 2;
        final width =
            ((box.maxWidth - 12 * (columns - 1)) / columns).floorToDouble();
        return Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            for (final (icon, title, grade, text) in guides)
              Container(
                width: width,
                height: 144,
                padding: const EdgeInsets.all(16),
                decoration: whiteBox(),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(icon, size: 30, color: levelOf(grade).$2),
                    const SizedBox(height: 8),
                    Text(title,
                        style: const TextStyle(fontSize: 13, color: subInk)),
                    const SizedBox(height: 2),
                    Text(text,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: ink)),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }
}

// ---------- 공통 부품 ----------
class GradePill extends StatelessWidget {
  final int? grade;
  final String suffix;
  const GradePill({super.key, required this.grade, this.suffix = ''});

  @override
  Widget build(BuildContext context) {
    final (label, color, _) = levelOf(grade);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withAlpha(24),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text('$label$suffix',
          style: TextStyle(
              fontSize: 13, color: color, fontWeight: FontWeight.bold)),
    );
  }
}

class StationCard extends StatelessWidget {
  final String sido, station, memo;
  final int rating;
  final Air? air;
  final List<Widget> actions;
  const StationCard({
    super.key,
    required this.sido,
    required this.station,
    required this.air,
    required this.actions,
    this.memo = '',
    this.rating = 0,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 8, 12),
      decoration: whiteBox(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(sido,
                        style: const TextStyle(fontSize: 12, color: subInk)),
                    Text(station,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: ink)),
                  ],
                ),
              ),
              ...actions,
            ],
          ),
          const SizedBox(height: 6),
          GradePill(grade: air?.totalGrade),
          const SizedBox(height: 12),
          Row(
            children: [
              metric('미세먼지', air?.pm10, '㎍/㎥', air?.pm10Grade),
              metric('초미세먼지', air?.pm25, '㎍/㎥', air?.pm25Grade),
              metric('오존', air?.o3, 'ppm', air?.o3Grade),
            ],
          ),
          const SizedBox(height: 8),
          Text('${air?.time ?? '-'} 측정',
              style: const TextStyle(fontSize: 12, color: subInk)),
          if (rating > 0 || memo.isNotEmpty) ...[
            const Divider(),
            if (rating > 0)
              Text('★' * rating,
                  style:
                      TextStyle(fontSize: 18, color: Colors.amber.shade800)),
            if (memo.isNotEmpty)
              Text(memo, style: const TextStyle(fontSize: 15, color: ink)),
          ],
        ],
      ),
    );
  }

  Widget metric(String name, num? value, String unit, int? grade) => Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(name, style: const TextStyle(fontSize: 12, color: subInk)),
            Text('${value ?? '-'}',
                style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                    color: levelOf(grade).$2)),
            Text(unit, style: const TextStyle(fontSize: 11, color: subInk)),
          ],
        ),
      );
}