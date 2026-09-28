// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'models.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_User _$UserFromJson(Map<String, dynamic> json) => _User(
  id: json['id'] as String,
  name: json['name'] as String,
  phone: json['phone'] as String,
  avatarUrl: json['avatarUrl'] as String?,
);

Map<String, dynamic> _$UserToJson(_User instance) => <String, dynamic>{
  'id': instance.id,
  'name': instance.name,
  'phone': instance.phone,
  'avatarUrl': instance.avatarUrl,
};

_LocationPoint _$LocationPointFromJson(Map<String, dynamic> json) =>
    _LocationPoint(
      latitude: (json['latitude'] as num).toDouble(),
      longitude: (json['longitude'] as num).toDouble(),
      address: json['address'] as String,
    );

Map<String, dynamic> _$LocationPointToJson(_LocationPoint instance) =>
    <String, dynamic>{
      'latitude': instance.latitude,
      'longitude': instance.longitude,
      'address': instance.address,
    };

_ServiceType _$ServiceTypeFromJson(Map<String, dynamic> json) => _ServiceType(
  id: json['id'] as String,
  name: json['name'] as String,
  description: json['description'] as String,
  available: json['available'] as bool,
);

Map<String, dynamic> _$ServiceTypeToJson(_ServiceType instance) =>
    <String, dynamic>{
      'id': instance.id,
      'name': instance.name,
      'description': instance.description,
      'available': instance.available,
    };

_FareEstimate _$FareEstimateFromJson(Map<String, dynamic> json) =>
    _FareEstimate(
      serviceId: json['serviceId'] as String,
      distanceMeters: (json['distanceMeters'] as num).toInt(),
      durationSeconds: (json['durationSeconds'] as num).toInt(),
      baseFare: (json['baseFare'] as num).toInt(),
      discount: (json['discount'] as num).toInt(),
      totalFare: (json['totalFare'] as num).toInt(),
    );

Map<String, dynamic> _$FareEstimateToJson(_FareEstimate instance) =>
    <String, dynamic>{
      'serviceId': instance.serviceId,
      'distanceMeters': instance.distanceMeters,
      'durationSeconds': instance.durationSeconds,
      'baseFare': instance.baseFare,
      'discount': instance.discount,
      'totalFare': instance.totalFare,
    };

_PaymentMethod _$PaymentMethodFromJson(Map<String, dynamic> json) =>
    _PaymentMethod(
      id: json['id'] as String,
      name: json['name'] as String,
      available: json['available'] as bool,
    );

Map<String, dynamic> _$PaymentMethodToJson(_PaymentMethod instance) =>
    <String, dynamic>{
      'id': instance.id,
      'name': instance.name,
      'available': instance.available,
    };

_Driver _$DriverFromJson(Map<String, dynamic> json) => _Driver(
  id: json['id'] as String,
  name: json['name'] as String,
  rating: (json['rating'] as num).toDouble(),
  vehicleName: json['vehicleName'] as String,
  plateNumber: json['plateNumber'] as String,
  currentLocation: LocationPoint.fromJson(
    json['currentLocation'] as Map<String, dynamic>,
  ),
);

Map<String, dynamic> _$DriverToJson(_Driver instance) => <String, dynamic>{
  'id': instance.id,
  'name': instance.name,
  'rating': instance.rating,
  'vehicleName': instance.vehicleName,
  'plateNumber': instance.plateNumber,
  'currentLocation': instance.currentLocation,
};

_Order _$OrderFromJson(Map<String, dynamic> json) => _Order(
  id: json['id'] as String,
  status: $enumDecode(_$OrderStatusEnumMap, json['status']),
  pickup: LocationPoint.fromJson(json['pickup'] as Map<String, dynamic>),
  destination: LocationPoint.fromJson(
    json['destination'] as Map<String, dynamic>,
  ),
  fare: FareEstimate.fromJson(json['fare'] as Map<String, dynamic>),
  paymentMethod: PaymentMethod.fromJson(
    json['paymentMethod'] as Map<String, dynamic>,
  ),
  driver: json['driver'] == null
      ? null
      : Driver.fromJson(json['driver'] as Map<String, dynamic>),
);

Map<String, dynamic> _$OrderToJson(_Order instance) => <String, dynamic>{
  'id': instance.id,
  'status': _$OrderStatusEnumMap[instance.status]!,
  'pickup': instance.pickup,
  'destination': instance.destination,
  'fare': instance.fare,
  'paymentMethod': instance.paymentMethod,
  'driver': instance.driver,
};

const _$OrderStatusEnumMap = {
  OrderStatus.pending: 'pending',
  OrderStatus.searchingDriver: 'searchingDriver',
  OrderStatus.driverAssigned: 'driverAssigned',
  OrderStatus.driverArriving: 'driverArriving',
  OrderStatus.driverArrived: 'driverArrived',
  OrderStatus.tripStarted: 'tripStarted',
  OrderStatus.completed: 'completed',
  OrderStatus.cancelled: 'cancelled',
};

_Voucher _$VoucherFromJson(Map<String, dynamic> json) => _Voucher(
  id: json['id'] as String,
  code: json['code'] as String,
  description: json['description'] as String,
  discount: (json['discount'] as num).toInt(),
  available: json['available'] as bool,
  expiresAt: json['expiresAt'] == null
      ? null
      : DateTime.parse(json['expiresAt'] as String),
  minTransaction: (json['minTransaction'] as num?)?.toInt(),
);

Map<String, dynamic> _$VoucherToJson(_Voucher instance) => <String, dynamic>{
  'id': instance.id,
  'code': instance.code,
  'description': instance.description,
  'discount': instance.discount,
  'available': instance.available,
  'expiresAt': instance.expiresAt?.toIso8601String(),
  'minTransaction': instance.minTransaction,
};
