import 'package:freezed_annotation/freezed_annotation.dart';

part 'models.freezed.dart';
part 'models.g.dart';

@freezed
abstract class User with _$User {
  const factory User({
    required String id,
    required String name,
    required String phone,
    String? avatarUrl,
  }) = _User;

  factory User.fromJson(Map<String, dynamic> json) => _$UserFromJson(json);
}

@freezed
abstract class LocationPoint with _$LocationPoint {
  const factory LocationPoint({
    required double latitude,
    required double longitude,
    required String address,
  }) = _LocationPoint;

  factory LocationPoint.fromJson(Map<String, dynamic> json) =>
      _$LocationPointFromJson(json);
}

@freezed
abstract class ServiceType with _$ServiceType {
  const factory ServiceType({
    required String id,
    required String name,
    required String description,
    required bool available,
  }) = _ServiceType;

  factory ServiceType.fromJson(Map<String, dynamic> json) =>
      _$ServiceTypeFromJson(json);
}

@freezed
abstract class FareEstimate with _$FareEstimate {
  const factory FareEstimate({
    required String serviceId,
    required int distanceMeters,
    required int durationSeconds,
    required int baseFare,
    required int discount,
    required int totalFare,
  }) = _FareEstimate;

  factory FareEstimate.fromJson(Map<String, dynamic> json) =>
      _$FareEstimateFromJson(json);
}

@freezed
abstract class PaymentMethod with _$PaymentMethod {
  const factory PaymentMethod({
    required String id,
    required String name,
    required bool available,
  }) = _PaymentMethod;

  factory PaymentMethod.fromJson(Map<String, dynamic> json) =>
      _$PaymentMethodFromJson(json);
}

enum OrderStatus {
  pending,
  searchingDriver,
  driverAssigned,
  driverArriving,
  driverArrived,
  tripStarted,
  completed,
  cancelled,
}

@freezed
abstract class Driver with _$Driver {
  const factory Driver({
    required String id,
    required String name,
    required double rating,
    required String vehicleName,
    required String plateNumber,
    required LocationPoint currentLocation,
  }) = _Driver;

  factory Driver.fromJson(Map<String, dynamic> json) => _$DriverFromJson(json);
}

@freezed
abstract class Order with _$Order {
  const factory Order({
    required String id,
    required OrderStatus status,
    required LocationPoint pickup,
    required LocationPoint destination,
    required FareEstimate fare,
    required PaymentMethod paymentMethod,
    Driver? driver,
  }) = _Order;

  factory Order.fromJson(Map<String, dynamic> json) => _$OrderFromJson(json);
}

@freezed
abstract class Voucher with _$Voucher {
  const factory Voucher({
    required String id,
    required String code,
    required String description,
    required int discount,
    required bool available,
    DateTime? expiresAt,
    int? minTransaction,
  }) = _Voucher;

  factory Voucher.fromJson(Map<String, dynamic> json) =>
      _$VoucherFromJson(json);
}
