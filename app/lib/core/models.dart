// 与后端接口返回的 JSON 一一对应，时间戳都是毫秒

int _int(dynamic v) => (v as num).toInt();

int? _intOrNull(dynamic v) => v == null ? null : (v as num).toInt();

double? _doubleOrNull(dynamic v) => v == null ? null : (v as num).toDouble();

DateTime _time(dynamic v) => DateTime.fromMillisecondsSinceEpoch((v as num).toInt());

DateTime? _timeOrNull(dynamic v) => v == null ? null : _time(v);

List<Map<String, dynamic>> _maps(dynamic v) => [
      for (final e in (v as List<dynamic>? ?? const <dynamic>[])) e as Map<String, dynamic>,
    ];

class AppUser {
  const AppUser({
    required this.id,
    required this.username,
    required this.name,
    required this.role,
    this.phone,
    this.skill,
  });

  factory AppUser.fromJson(Map<String, dynamic> j) => AppUser(
        id: _int(j['id']),
        username: j['username'] as String,
        name: j['name'] as String,
        role: j['role'] as String,
        phone: j['phone'] as String?,
        skill: j['skill'] as String?,
      );

  final int id;
  final String username;
  final String name;
  final String role;
  final String? phone;
  final String? skill;

  Map<String, dynamic> toJson() => {
        'id': id,
        'username': username,
        'name': name,
        'role': role,
        'phone': phone,
        'skill': skill,
      };
}

class OrderPhoto {
  const OrderPhoto({required this.id, required this.kind, required this.url});

  factory OrderPhoto.fromJson(Map<String, dynamic> j) => OrderPhoto(
        id: _int(j['id']),
        kind: j['kind'] as String,
        url: j['url'] as String,
      );

  final int id;
  final String kind;
  final String url;

  bool get isRepair => kind == 'repair';
}

class OrderLog {
  const OrderLog({required this.action, required this.createdAt, this.note, this.actorName});

  factory OrderLog.fromJson(Map<String, dynamic> j) => OrderLog(
        action: j['action'] as String,
        note: j['note'] as String?,
        createdAt: _time(j['created_at']),
        actorName: j['actor_name'] as String?,
      );

  final String action;
  final String? note;
  final DateTime createdAt;
  final String? actorName;
}

class OrderMaterial {
  const OrderMaterial({required this.name, required this.unit, required this.quantity});

  factory OrderMaterial.fromJson(Map<String, dynamic> j) => OrderMaterial(
        name: j['name'] as String,
        unit: j['unit'] as String,
        quantity: _int(j['quantity']),
      );

  final String name;
  final String unit;
  final int quantity;
}

class OrderReview {
  const OrderReview({required this.rating, this.comment});

  factory OrderReview.fromJson(Map<String, dynamic> j) => OrderReview(
        rating: _int(j['rating']),
        comment: j['comment'] as String?,
      );

  final int rating;
  final String? comment;
}

class RepairOrder {
  const RepairOrder({
    required this.id,
    required this.orderNo,
    required this.status,
    required this.priority,
    required this.category,
    required this.description,
    required this.location,
    required this.overdue,
    required this.urgeCount,
    required this.createdAt,
    required this.dueAt,
    required this.reporterName,
    required this.photoCount,
    this.lat,
    this.lng,
    this.aiCategory,
    this.aiConfidence,
    this.aiSummary,
    this.assignedAt,
    this.startedAt,
    this.doneAt,
    this.reporterPhone,
    this.workerId,
    this.workerName,
    this.workerPhone,
    this.photos = const [],
    this.logs = const [],
    this.materials = const [],
    this.review,
  });

  // 列表接口不带 photos、logs、materials、review，详情接口带；缺失时按空处理
  factory RepairOrder.fromJson(Map<String, dynamic> j) => RepairOrder(
        id: _int(j['id']),
        orderNo: j['order_no'] as String,
        status: j['status'] as String,
        priority: j['priority'] as String,
        category: j['category'] as String,
        description: j['description'] as String,
        location: (j['location'] as String?) ?? '未填写',
        lat: _doubleOrNull(j['lat']),
        lng: _doubleOrNull(j['lng']),
        aiCategory: j['ai_category'] as String?,
        aiConfidence: _doubleOrNull(j['ai_confidence']),
        aiSummary: j['ai_summary'] as String?,
        overdue: ((j['overdue'] as num?) ?? 0) != 0,
        urgeCount: _int(j['urge_count'] ?? 0),
        createdAt: _time(j['created_at']),
        dueAt: _time(j['due_at']),
        assignedAt: _timeOrNull(j['assigned_at']),
        startedAt: _timeOrNull(j['started_at']),
        doneAt: _timeOrNull(j['done_at']),
        reporterName: (j['reporter_name'] as String?) ?? '',
        reporterPhone: j['reporter_phone'] as String?,
        workerId: _intOrNull(j['worker_id']),
        workerName: j['worker_name'] as String?,
        workerPhone: j['worker_phone'] as String?,
        photoCount: _int(j['photo_count'] ?? 0),
        photos: _maps(j['photos']).map(OrderPhoto.fromJson).toList(),
        logs: _maps(j['logs']).map(OrderLog.fromJson).toList(),
        materials: _maps(j['materials']).map(OrderMaterial.fromJson).toList(),
        review: j['review'] == null ? null : OrderReview.fromJson(j['review'] as Map<String, dynamic>),
      );

  final int id;
  final String orderNo;
  final String status;
  final String priority;
  final String category;
  final String description;
  final String location;
  final double? lat;
  final double? lng;
  final String? aiCategory;
  final double? aiConfidence;
  final String? aiSummary;
  final bool overdue;
  final int urgeCount;
  final DateTime createdAt;
  final DateTime dueAt;
  final DateTime? assignedAt;
  final DateTime? startedAt;
  final DateTime? doneAt;
  final String reporterName;
  final String? reporterPhone;
  final int? workerId;
  final String? workerName;
  final String? workerPhone;
  final int photoCount;
  final List<OrderPhoto> photos;
  final List<OrderLog> logs;
  final List<OrderMaterial> materials;
  final OrderReview? review;

  bool get isUrgent => priority == 'urgent';

  bool get isActive => const ['pending', 'open', 'assigned', 'processing'].contains(status);

  List<OrderPhoto> get reportPhotos => photos.where((p) => !p.isRepair).toList();

  List<OrderPhoto> get repairPhotos => photos.where((p) => p.isRepair).toList();
}

class RoomInfo {
  const RoomInfo({required this.id, required this.room});

  factory RoomInfo.fromJson(Map<String, dynamic> j) => RoomInfo(id: _int(j['id']), room: j['room'] as String);

  final int id;
  final String room;
}

class BuildingInfo {
  const BuildingInfo({required this.name, required this.rooms});

  factory BuildingInfo.fromJson(Map<String, dynamic> j) => BuildingInfo(
        name: j['building'] as String,
        rooms: _maps(j['rooms']).map(RoomInfo.fromJson).toList(),
      );

  final String name;
  final List<RoomInfo> rooms;
}

class MaterialInfo {
  const MaterialInfo({required this.id, required this.name, required this.unit});

  factory MaterialInfo.fromJson(Map<String, dynamic> j) => MaterialInfo(
        id: _int(j['id']),
        name: j['name'] as String,
        unit: j['unit'] as String,
      );

  final int id;
  final String name;
  final String unit;
}

class RepairMeta {
  const RepairMeta({required this.categories, required this.buildings, required this.materials});

  factory RepairMeta.fromJson(Map<String, dynamic> j) => RepairMeta(
        categories: [for (final c in j['categories'] as List<dynamic>) c as String],
        buildings: _maps(j['buildings']).map(BuildingInfo.fromJson).toList(),
        materials: _maps(j['materials']).map(MaterialInfo.fromJson).toList(),
      );

  final List<String> categories;
  final List<BuildingInfo> buildings;
  final List<MaterialInfo> materials;
}

class AppNotice {
  const AppNotice({
    required this.id,
    required this.type,
    required this.title,
    required this.isRead,
    required this.createdAt,
    this.orderId,
    this.body,
  });

  factory AppNotice.fromJson(Map<String, dynamic> j) => AppNotice(
        id: _int(j['id']),
        orderId: _intOrNull(j['order_id']),
        type: j['type'] as String,
        title: j['title'] as String,
        body: j['body'] as String?,
        isRead: _int(j['is_read']) != 0,
        createdAt: _time(j['created_at']),
      );

  final int id;
  final int? orderId;
  final String type;
  final String title;
  final String? body;
  final bool isRead;
  final DateTime createdAt;
}
