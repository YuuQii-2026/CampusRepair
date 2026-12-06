// 管理端接口的数据模型，字段与后端 /admin/stats/* 和 /admin/workers 一一对应

int _i(dynamic v) => (v as num).toInt();

double? _d(dynamic v) => v == null ? null : (v as num).toDouble();

class AdminOverview {
  const AdminOverview({
    required this.total,
    required this.byStatus,
    required this.todayNew,
    required this.overdueActive,
    required this.overdueTotal,
    this.avgRating,
  });

  factory AdminOverview.fromJson(Map<String, dynamic> j) => AdminOverview(
        total: _i(j['total']),
        byStatus: {
          for (final e in (j['byStatus'] as Map<String, dynamic>).entries) e.key: _i(e.value),
        },
        todayNew: _i(j['todayNew']),
        overdueActive: _i(j['overdueActive']),
        overdueTotal: _i(j['overdueTotal']),
        avgRating: _d(j['avgRating']),
      );

  final int total;
  final Map<String, int> byStatus;
  final int todayNew;
  final int overdueActive;
  final int overdueTotal;
  final double? avgRating;

  int count(String status) => byStatus[status] ?? 0;
}

class DamageItem {
  const DamageItem(this.label, this.total);

  factory DamageItem.fromJson(Map<String, dynamic> j) => DamageItem(j['label'] as String, _i(j['total']));

  final String label;
  final int total;
}

class WorkerLoad {
  const WorkerLoad({required this.id, required this.name, required this.activeCount, this.phone, this.skill});

  factory WorkerLoad.fromJson(Map<String, dynamic> j) => WorkerLoad(
        id: _i(j['id']),
        name: j['name'] as String,
        phone: j['phone'] as String?,
        skill: j['skill'] as String?,
        activeCount: _i(j['active_count']),
      );

  final int id;
  final String name;
  final String? phone;
  final String? skill;
  final int activeCount;

  List<String> get skills => (skill ?? '').split(',').map((s) => s.trim()).where((s) => s.isNotEmpty).toList();
}

class WorkerStat {
  const WorkerStat({
    required this.id,
    required this.name,
    required this.doneCount,
    required this.activeCount,
    required this.overdueCount,
    required this.overdueRate,
    required this.checkinCount,
    required this.checkinDays,
    this.skill,
    this.avgMinutes,
    this.avgRating,
    this.lastCheckin,
  });

  factory WorkerStat.fromJson(Map<String, dynamic> j) => WorkerStat(
        id: _i(j['id']),
        name: j['name'] as String,
        skill: j['skill'] as String?,
        doneCount: _i(j['done_count']),
        activeCount: _i(j['active_count']),
        avgMinutes: _d(j['avg_minutes']),
        avgRating: _d(j['avg_rating']),
        overdueCount: _i(j['overdue_count']),
        overdueRate: _d(j['overdue_rate']) ?? 0,
        checkinCount: _i(j['checkin_count']),
        checkinDays: _i(j['checkin_days']),
        lastCheckin: j['last_checkin'] == null ? null : DateTime.fromMillisecondsSinceEpoch(_i(j['last_checkin'])),
      );

  final int id;
  final String name;
  final String? skill;
  final int doneCount;
  final int activeCount;
  final double? avgMinutes;
  final double? avgRating;
  final int overdueCount;
  final double overdueRate;
  final int checkinCount;
  final int checkinDays;
  final DateTime? lastCheckin;
}

class DashboardData {
  const DashboardData(this.overview, this.byBuilding, this.byCategory, this.byMonth);

  final AdminOverview overview;
  final List<DamageItem> byBuilding;
  final List<DamageItem> byCategory;
  final List<DamageItem> byMonth;
}
