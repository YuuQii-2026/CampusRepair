import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

const Map<String, String> kStatusLabels = {
  'pending': '待派单',
  'open': '工单广场',
  'assigned': '已派单',
  'processing': '处理中',
  'done': '已完成',
  'reviewed': '已评价',
};

String statusLabel(String status) => kStatusLabels[status] ?? status;

Color statusColor(String status) => switch (status) {
      'pending' => Colors.orange,
      'open' => Colors.deepPurple,
      'assigned' => Colors.blue,
      'processing' => Colors.teal,
      'done' => Colors.green,
      _ => Colors.grey,
    };

String priorityLabel(String priority) => priority == 'urgent' ? '紧急' : '普通';

String roleLabel(String role) => switch (role) {
      'worker' => '维修人员',
      'admin' => '管理员',
      _ => '报修人',
    };

IconData categoryIcon(String category) => switch (category) {
      '水电' => Icons.water_drop,
      '门窗' => Icons.door_front_door,
      '家具' => Icons.chair,
      '网络' => Icons.wifi,
      '空调' => Icons.ac_unit,
      '照明' => Icons.lightbulb,
      _ => Icons.build,
    };

final DateFormat _shortFormat = DateFormat('MM-dd HH:mm');
final DateFormat _fullFormat = DateFormat('yyyy-MM-dd HH:mm');

String formatTime(DateTime t) => _shortFormat.format(t);

String formatFullTime(DateTime t) => _fullFormat.format(t);
