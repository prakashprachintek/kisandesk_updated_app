class NotificationData {
  final String title;
  final String body;
  final String reqId;
  final String machineryType;
  final String workType;
  final String workDate;
  final String description;
  final String workInQuantity;
  final String farmerName;
  final String phone;
  bool read;
  final DateTime createdAt;

  NotificationData({
    required this.title,
    required this.body,
    required this.reqId,
    required this.machineryType,
    required this.workType,
    required this.workDate,
    required this.description,
    required this.workInQuantity,
    required this.farmerName,
    required this.phone,
    this.read = false,
    required this.createdAt,
  });

  factory NotificationData.fromMap(Map<String, dynamic> map) {
    // First non-empty value among [keys], as a string. Pushes from the
    // older booking flow and the machine_request_order flow name some
    // fields differently (e.g. reqId vs requestId / _id).
    String pick(List<String> keys) {
      for (final key in keys) {
        final value = map[key];
        if (value == null) continue;
        final text = value.toString().trim();
        if (text.isNotEmpty && text != 'null') return text;
      }
      return '';
    }

    final read = map['read'];
    return NotificationData(
      title: pick(['title']),
      body: pick(['body']),
      reqId: pick([
        'reqId',
        'requestId',
        'request_id',
        'machine_request_order_id',
        'orderId',
        '_id',
        'id',
      ]),
      machineryType: pick([
        'machineryType',
        'machinery_type',
        'machineName',
        'machine_name',
      ]),
      workType: pick(['workType', 'work_type']),
      workDate: pick(['workDate', 'work_date']),
      description: pick(['description']),
      workInQuantity: pick(['workInQuantity', 'work_in_quantity']),
      farmerName: pick(['farmerName', 'farmer_name']),
      phone: pick(['phone', 'farmer_phone']),
      read: read == true || read.toString() == 'true',
      createdAt: DateTime.tryParse(pick(['created_at', 'createdAt'])) ??
          DateTime.now(),
    );
  }

  /// True when the push carried none of the job details the request popup
  /// shows (the machine_request_order push only sends ids + title/body).
  bool get isMissingDetails =>
      machineryType.isEmpty &&
      workType.isEmpty &&
      workDate.isEmpty &&
      workInQuantity.isEmpty;

  /// Fills empty fields from [other], keeping anything already present.
  NotificationData mergeMissing(NotificationData other) {
    String or(String a, String b) => a.isNotEmpty ? a : b;
    return NotificationData(
      title: or(title, other.title),
      body: or(body, other.body),
      reqId: or(reqId, other.reqId),
      machineryType: or(machineryType, other.machineryType),
      workType: or(workType, other.workType),
      workDate: or(workDate, other.workDate),
      description: or(description, other.description),
      workInQuantity: or(workInQuantity, other.workInQuantity),
      farmerName: or(farmerName, other.farmerName),
      phone: or(phone, other.phone),
      read: read,
      createdAt: createdAt,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'title': title,
      'body': body,
      'reqId': reqId,
      'machineryType': machineryType,
      'workType': workType,
      'workDate': workDate,
      'description': description,
      'workInQuantity': workInQuantity,
      'farmerName': farmerName,
      'phone': phone,
      'read': read,
      'created_at': createdAt.toIso8601String(),
    };
  }
}