// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'api_models.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_ApiLocation _$ApiLocationFromJson(Map<String, dynamic> json) => _ApiLocation(
  address: json['address'] as String,
  lat: (json['lat'] as num).toDouble(),
  lng: (json['lng'] as num).toDouble(),
);

Map<String, dynamic> _$ApiLocationToJson(_ApiLocation instance) =>
    <String, dynamic>{
      'address': instance.address,
      'lat': instance.lat,
      'lng': instance.lng,
    };

_ApiCustomerProfile _$ApiCustomerProfileFromJson(Map<String, dynamic> json) =>
    _ApiCustomerProfile(
      id: json['id'] as String,
      name: json['name'] as String,
      email: json['email'] as String,
      phone: json['phone'] as String,
      status: json['status'] as String,
      balance: (json['balance'] as num?)?.toInt() ?? 0,
      createdAt: json['created_at'] == null
          ? null
          : DateTime.parse(json['created_at'] as String),
    );

Map<String, dynamic> _$ApiCustomerProfileToJson(_ApiCustomerProfile instance) =>
    <String, dynamic>{
      'id': instance.id,
      'name': instance.name,
      'email': instance.email,
      'phone': instance.phone,
      'status': instance.status,
      'balance': instance.balance,
      'created_at': ?instance.createdAt?.toIso8601String(),
    };

_ApiAuthSession _$ApiAuthSessionFromJson(Map<String, dynamic> json) =>
    _ApiAuthSession(
      user: ApiCustomerProfile.fromJson(json['user'] as Map<String, dynamic>),
      accessToken: json['access_token'] as String,
      refreshToken: json['refresh_token'] as String,
      expiresIn: (json['expires_in'] as num).toInt(),
    );

Map<String, dynamic> _$ApiAuthSessionToJson(_ApiAuthSession instance) =>
    <String, dynamic>{
      'user': instance.user.toJson(),
      'access_token': instance.accessToken,
      'refresh_token': instance.refreshToken,
      'expires_in': instance.expiresIn,
    };

_ApiParty _$ApiPartyFromJson(Map<String, dynamic> json) => _ApiParty(
  id: json['id'] as String,
  name: json['name'] as String,
  phone: json['phone'] as String?,
);

Map<String, dynamic> _$ApiPartyToJson(_ApiParty instance) => <String, dynamic>{
  'id': instance.id,
  'name': instance.name,
  'phone': ?instance.phone,
};

_ApiDriverSummary _$ApiDriverSummaryFromJson(Map<String, dynamic> json) =>
    _ApiDriverSummary(
      id: json['id'] as String,
      name: json['name'] as String,
      phone: json['phone'] as String? ?? '',
      vehicleType: json['vehicle_type'] as String? ?? '',
      plateNumber: json['plate_number'] as String? ?? '',
      status: json['status'] as String? ?? 'offline',
      isOnline: json['is_online'] as bool? ?? false,
      rating: (json['rating'] as num?)?.toDouble(),
      ratingCount: (json['rating_count'] as num?)?.toInt() ?? 0,
    );

Map<String, dynamic> _$ApiDriverSummaryToJson(_ApiDriverSummary instance) =>
    <String, dynamic>{
      'id': instance.id,
      'name': instance.name,
      'phone': instance.phone,
      'vehicle_type': instance.vehicleType,
      'plate_number': instance.plateNumber,
      'status': instance.status,
      'is_online': instance.isOnline,
      'rating': ?instance.rating,
      'rating_count': instance.ratingCount,
    };

_ApiCancelInfo _$ApiCancelInfoFromJson(Map<String, dynamic> json) =>
    _ApiCancelInfo(
      reason: json['reason'] as String?,
      by: json['by'] as String?,
      at: json['at'] == null ? null : DateTime.parse(json['at'] as String),
    );

Map<String, dynamic> _$ApiCancelInfoToJson(_ApiCancelInfo instance) =>
    <String, dynamic>{
      'reason': ?instance.reason,
      'by': ?instance.by,
      'at': ?instance.at?.toIso8601String(),
    };

_ApiOrderEvent _$ApiOrderEventFromJson(Map<String, dynamic> json) =>
    _ApiOrderEvent(
      id: json['id'] as String,
      fromStatus: _$JsonConverterFromJson<String, OrderStatus>(
        json['from_status'],
        const OrderStatusConverter().fromJson,
      ),
      toStatus: const OrderStatusConverter().fromJson(
        json['to_status'] as String,
      ),
      actorType: json['actor_type'] as String,
      actorId: json['actor_id'] as String?,
      actorName: json['actor_name'] as String?,
      note: json['note'] as String?,
      createdAt: DateTime.parse(json['created_at'] as String),
    );

Map<String, dynamic> _$ApiOrderEventToJson(_ApiOrderEvent instance) =>
    <String, dynamic>{
      'id': instance.id,
      'from_status': ?_$JsonConverterToJson<String, OrderStatus>(
        instance.fromStatus,
        const OrderStatusConverter().toJson,
      ),
      'to_status': const OrderStatusConverter().toJson(instance.toStatus),
      'actor_type': instance.actorType,
      'actor_id': ?instance.actorId,
      'actor_name': ?instance.actorName,
      'note': ?instance.note,
      'created_at': instance.createdAt.toIso8601String(),
    };

Value? _$JsonConverterFromJson<Json, Value>(
  Object? json,
  Value? Function(Json json) fromJson,
) => json == null ? null : fromJson(json as Json);

Json? _$JsonConverterToJson<Json, Value>(
  Value? value,
  Json? Function(Value value) toJson,
) => value == null ? null : toJson(value);

_ApiOrderRating _$ApiOrderRatingFromJson(Map<String, dynamic> json) =>
    _ApiOrderRating(
      orderId: json['order_id'] as String,
      stars: (json['stars'] as num).toInt(),
      comment: json['comment'] as String?,
      createdAt: json['created_at'] == null
          ? null
          : DateTime.parse(json['created_at'] as String),
    );

Map<String, dynamic> _$ApiOrderRatingToJson(_ApiOrderRating instance) =>
    <String, dynamic>{
      'order_id': instance.orderId,
      'stars': instance.stars,
      'comment': ?instance.comment,
      'created_at': ?instance.createdAt?.toIso8601String(),
    };

_ApiOrder _$ApiOrderFromJson(Map<String, dynamic> json) => _ApiOrder(
  id: json['id'] as String,
  code: json['code'] as String,
  status: const OrderStatusConverter().fromJson(json['status'] as String),
  serviceType: json['service_type'] as String,
  customer: json['customer'] == null
      ? null
      : ApiParty.fromJson(json['customer'] as Map<String, dynamic>),
  driver: json['driver'] == null
      ? null
      : ApiDriverSummary.fromJson(json['driver'] as Map<String, dynamic>),
  pickup: ApiLocation.fromJson(json['pickup'] as Map<String, dynamic>),
  drop: ApiLocation.fromJson(json['drop'] as Map<String, dynamic>),
  distanceMeters: (json['distance_meters'] as num?)?.toInt() ?? 0,
  fare: (json['fare'] as num?)?.toInt() ?? 0,
  discount: (json['discount'] as num?)?.toInt() ?? 0,
  total: (json['total'] as num?)?.toInt() ?? 0,
  voucherCode: json['voucher_code'] as String?,
  paymentMethod: json['payment_method'] as String? ?? 'cash',
  rating: json['rating'] == null
      ? null
      : ApiOrderRating.fromJson(json['rating'] as Map<String, dynamic>),
  cancel: json['cancel'] == null
      ? null
      : ApiCancelInfo.fromJson(json['cancel'] as Map<String, dynamic>),
  allowedNextStatuses:
      (json['allowed_next_statuses'] as List<dynamic>?)
          ?.map((e) => const OrderStatusConverter().fromJson(e as String))
          .toList() ??
      const [],
  canCancel: json['can_cancel'] as bool? ?? false,
  createdAt: json['created_at'] == null
      ? null
      : DateTime.parse(json['created_at'] as String),
  updatedAt: json['updated_at'] == null
      ? null
      : DateTime.parse(json['updated_at'] as String),
  timeline:
      (json['timeline'] as List<dynamic>?)
          ?.map((e) => ApiOrderEvent.fromJson(e as Map<String, dynamic>))
          .toList() ??
      const [],
);

Map<String, dynamic> _$ApiOrderToJson(_ApiOrder instance) => <String, dynamic>{
  'id': instance.id,
  'code': instance.code,
  'status': const OrderStatusConverter().toJson(instance.status),
  'service_type': instance.serviceType,
  'customer': ?instance.customer?.toJson(),
  'driver': ?instance.driver?.toJson(),
  'pickup': instance.pickup.toJson(),
  'drop': instance.drop.toJson(),
  'distance_meters': instance.distanceMeters,
  'fare': instance.fare,
  'discount': instance.discount,
  'total': instance.total,
  'voucher_code': ?instance.voucherCode,
  'payment_method': instance.paymentMethod,
  'rating': ?instance.rating?.toJson(),
  'cancel': ?instance.cancel?.toJson(),
  'allowed_next_statuses': instance.allowedNextStatuses
      .map(const OrderStatusConverter().toJson)
      .toList(),
  'can_cancel': instance.canCancel,
  'created_at': ?instance.createdAt?.toIso8601String(),
  'updated_at': ?instance.updatedAt?.toIso8601String(),
  'timeline': instance.timeline.map((e) => e.toJson()).toList(),
};

_ApiRoutePoint _$ApiRoutePointFromJson(Map<String, dynamic> json) =>
    _ApiRoutePoint(
      lat: (json['lat'] as num).toDouble(),
      lng: (json['lng'] as num).toDouble(),
    );

Map<String, dynamic> _$ApiRoutePointToJson(_ApiRoutePoint instance) =>
    <String, dynamic>{'lat': instance.lat, 'lng': instance.lng};

_ApiRouteGeometry _$ApiRouteGeometryFromJson(Map<String, dynamic> json) =>
    _ApiRouteGeometry(
      type: json['type'] as String? ?? 'LineString',
      coordinates:
          (json['coordinates'] as List<dynamic>?)
              ?.map(
                (e) => (e as List<dynamic>)
                    .map((e) => (e as num).toDouble())
                    .toList(),
              )
              .toList() ??
          const [],
    );

Map<String, dynamic> _$ApiRouteGeometryToJson(_ApiRouteGeometry instance) =>
    <String, dynamic>{
      'type': instance.type,
      'coordinates': instance.coordinates,
    };

_ApiRoute _$ApiRouteFromJson(Map<String, dynamic> json) => _ApiRoute(
  orderId: json['order_id'] as String,
  status: const OrderStatusConverter().fromJson(json['status'] as String),
  leg: const RouteLegConverter().fromJson(json['leg'] as String),
  label: json['label'] as String? ?? '',
  provider: json['provider'] == null
      ? RouteProvider.fallback
      : const RouteProviderConverter().fromJson(json['provider'] as String),
  origin: ApiRoutePoint.fromJson(json['origin'] as Map<String, dynamic>),
  destination: ApiRoutePoint.fromJson(
    json['destination'] as Map<String, dynamic>,
  ),
  distanceMeters: (json['distance_meters'] as num?)?.toInt() ?? 0,
  durationSeconds: (json['duration_seconds'] as num?)?.toInt() ?? 0,
  computedAt: json['computed_at'] == null
      ? null
      : DateTime.parse(json['computed_at'] as String),
  cached: json['cached'] as bool? ?? false,
  points: (json['points'] as List<dynamic>?)
      ?.map((e) => ApiRoutePoint.fromJson(e as Map<String, dynamic>))
      .toList(),
  geometry: json['geometry'] == null
      ? null
      : ApiRouteGeometry.fromJson(json['geometry'] as Map<String, dynamic>),
);

Map<String, dynamic> _$ApiRouteToJson(_ApiRoute instance) => <String, dynamic>{
  'order_id': instance.orderId,
  'status': const OrderStatusConverter().toJson(instance.status),
  'leg': const RouteLegConverter().toJson(instance.leg),
  'label': instance.label,
  'provider': const RouteProviderConverter().toJson(instance.provider),
  'origin': instance.origin.toJson(),
  'destination': instance.destination.toJson(),
  'distance_meters': instance.distanceMeters,
  'duration_seconds': instance.durationSeconds,
  'computed_at': ?instance.computedAt?.toIso8601String(),
  'cached': instance.cached,
  'points': ?instance.points?.map((e) => e.toJson()).toList(),
  'geometry': ?instance.geometry?.toJson(),
};

_ApiRouteProgress _$ApiRouteProgressFromJson(Map<String, dynamic> json) =>
    _ApiRouteProgress(
      index: (json['index'] as num?)?.toInt() ?? 0,
      snapped: ApiRoutePoint.fromJson(json['snapped'] as Map<String, dynamic>),
      traveledMeters: (json['traveled_meters'] as num?)?.toInt() ?? 0,
      remainingMeters: (json['remaining_meters'] as num?)?.toInt() ?? 0,
      ratio: (json['ratio'] as num?)?.toDouble() ?? 0,
      bearingDegrees: (json['bearing_degrees'] as num?)?.toDouble() ?? 0,
      etaSeconds: (json['eta_seconds'] as num?)?.toInt() ?? 0,
    );

Map<String, dynamic> _$ApiRouteProgressToJson(_ApiRouteProgress instance) =>
    <String, dynamic>{
      'index': instance.index,
      'snapped': instance.snapped.toJson(),
      'traveled_meters': instance.traveledMeters,
      'remaining_meters': instance.remainingMeters,
      'ratio': instance.ratio,
      'bearing_degrees': instance.bearingDegrees,
      'eta_seconds': instance.etaSeconds,
    };

_ApiDriverLocation _$ApiDriverLocationFromJson(Map<String, dynamic> json) =>
    _ApiDriverLocation(
      lat: (json['lat'] as num).toDouble(),
      lng: (json['lng'] as num).toDouble(),
      updatedAt: json['updated_at'] == null
          ? null
          : DateTime.parse(json['updated_at'] as String),
    );

Map<String, dynamic> _$ApiDriverLocationToJson(_ApiDriverLocation instance) =>
    <String, dynamic>{
      'lat': instance.lat,
      'lng': instance.lng,
      'updated_at': ?instance.updatedAt?.toIso8601String(),
    };

_ApiChannelInfo _$ApiChannelInfoFromJson(Map<String, dynamic> json) =>
    _ApiChannelInfo(
      path: json['path'] as String? ?? '',
      ticketPath: json['ticket_path'] as String? ?? '',
      ticketQueryParam: json['ticket_query_param'] as String? ?? 'ticket',
      ticketHeader: json['ticket_header'] as String? ?? 'x-channel-ticket',
      protocolVersion: (json['protocol_version'] as num?)?.toInt() ?? 1,
      heartbeatSeconds: (json['heartbeat_seconds'] as num?)?.toInt() ?? 30,
    );

Map<String, dynamic> _$ApiChannelInfoToJson(_ApiChannelInfo instance) =>
    <String, dynamic>{
      'path': instance.path,
      'ticket_path': instance.ticketPath,
      'ticket_query_param': instance.ticketQueryParam,
      'ticket_header': instance.ticketHeader,
      'protocol_version': instance.protocolVersion,
      'heartbeat_seconds': instance.heartbeatSeconds,
    };

_ApiChannelTicket _$ApiChannelTicketFromJson(Map<String, dynamic> json) =>
    _ApiChannelTicket(
      url: json['url'] as String,
      ticket: json['ticket'] as String,
      ticketHeader: json['ticket_header'] as String? ?? 'x-channel-ticket',
      ticketQueryParam: json['ticket_query_param'] as String? ?? 'ticket',
      expiresInSeconds: (json['expires_in_seconds'] as num?)?.toInt() ?? 60,
      heartbeatSeconds: (json['heartbeat_seconds'] as num?)?.toInt() ?? 30,
      protocolVersion: (json['protocol_version'] as num?)?.toInt() ?? 1,
    );

Map<String, dynamic> _$ApiChannelTicketToJson(_ApiChannelTicket instance) =>
    <String, dynamic>{
      'url': instance.url,
      'ticket': instance.ticket,
      'ticket_header': instance.ticketHeader,
      'ticket_query_param': instance.ticketQueryParam,
      'expires_in_seconds': instance.expiresInSeconds,
      'heartbeat_seconds': instance.heartbeatSeconds,
      'protocol_version': instance.protocolVersion,
    };

_ApiChatImage _$ApiChatImageFromJson(Map<String, dynamic> json) =>
    _ApiChatImage(
      url: json['url'] as String,
      mime: json['mime'] as String? ?? '',
      width: (json['width'] as num?)?.toInt() ?? 0,
      height: (json['height'] as num?)?.toInt() ?? 0,
      bytes: (json['bytes'] as num?)?.toInt() ?? 0,
    );

Map<String, dynamic> _$ApiChatImageToJson(_ApiChatImage instance) =>
    <String, dynamic>{
      'url': instance.url,
      'mime': instance.mime,
      'width': instance.width,
      'height': instance.height,
      'bytes': instance.bytes,
    };

_ApiChatMessage _$ApiChatMessageFromJson(Map<String, dynamic> json) =>
    _ApiChatMessage(
      id: json['id'] as String,
      orderId: json['order_id'] as String,
      senderRole: const ChatSenderRoleConverter().fromJson(
        json['sender_role'] as String,
      ),
      senderId: json['sender_id'] as String? ?? '',
      senderName: json['sender_name'] as String? ?? '',
      body: json['body'] as String,
      image: json['image'] == null
          ? null
          : ApiChatImage.fromJson(json['image'] as Map<String, dynamic>),
      readAt: json['read_at'] == null
          ? null
          : DateTime.parse(json['read_at'] as String),
      createdAt: DateTime.parse(json['created_at'] as String),
    );

Map<String, dynamic> _$ApiChatMessageToJson(
  _ApiChatMessage instance,
) => <String, dynamic>{
  'id': instance.id,
  'order_id': instance.orderId,
  'sender_role': const ChatSenderRoleConverter().toJson(instance.senderRole),
  'sender_id': instance.senderId,
  'sender_name': instance.senderName,
  'body': instance.body,
  'image': ?instance.image?.toJson(),
  'read_at': ?instance.readAt?.toIso8601String(),
  'created_at': instance.createdAt.toIso8601String(),
};

_ApiOrderTracking _$ApiOrderTrackingFromJson(Map<String, dynamic> json) =>
    _ApiOrderTracking(
      orderId: json['order_id'] as String,
      status: const OrderStatusConverter().fromJson(json['status'] as String),
      driver: json['driver'] == null
          ? null
          : ApiDriverSummary.fromJson(json['driver'] as Map<String, dynamic>),
      driverLocation: json['driver_location'] == null
          ? null
          : ApiDriverLocation.fromJson(
              json['driver_location'] as Map<String, dynamic>,
            ),
      route: json['route'] == null
          ? null
          : ApiRoute.fromJson(json['route'] as Map<String, dynamic>),
      progress: json['progress'] == null
          ? null
          : ApiRouteProgress.fromJson(json['progress'] as Map<String, dynamic>),
      channel: json['channel'] == null
          ? null
          : ApiChannelInfo.fromJson(json['channel'] as Map<String, dynamic>),
    );

Map<String, dynamic> _$ApiOrderTrackingToJson(_ApiOrderTracking instance) =>
    <String, dynamic>{
      'order_id': instance.orderId,
      'status': const OrderStatusConverter().toJson(instance.status),
      'driver': ?instance.driver?.toJson(),
      'driver_location': ?instance.driverLocation?.toJson(),
      'route': ?instance.route?.toJson(),
      'progress': ?instance.progress?.toJson(),
      'channel': ?instance.channel?.toJson(),
    };

_ApiPaymentMethod _$ApiPaymentMethodFromJson(Map<String, dynamic> json) =>
    _ApiPaymentMethod(
      id: json['id'] as String,
      name: json['name'] as String,
      description: json['description'] as String? ?? '',
      balance: (json['balance'] as num?)?.toInt(),
      available: json['available'] as bool? ?? true,
    );

Map<String, dynamic> _$ApiPaymentMethodToJson(_ApiPaymentMethod instance) =>
    <String, dynamic>{
      'id': instance.id,
      'name': instance.name,
      'description': instance.description,
      'balance': ?instance.balance,
      'available': instance.available,
    };

_ApiVoucher _$ApiVoucherFromJson(Map<String, dynamic> json) => _ApiVoucher(
  id: json['id'] as String,
  code: json['code'] as String,
  description: json['description'] as String? ?? '',
  type: json['type'] as String? ?? 'fixed',
  value: (json['value'] as num?)?.toInt() ?? 0,
  maxDiscount: (json['max_discount'] as num?)?.toInt(),
  minFare: (json['min_fare'] as num?)?.toInt() ?? 0,
  quota: (json['quota'] as num?)?.toInt() ?? 0,
  usedCount: (json['used_count'] as num?)?.toInt() ?? 0,
  startsAt: json['starts_at'] == null
      ? null
      : DateTime.parse(json['starts_at'] as String),
  endsAt: json['ends_at'] == null
      ? null
      : DateTime.parse(json['ends_at'] as String),
  isActive: json['is_active'] as bool? ?? true,
  discount: (json['discount'] as num?)?.toInt(),
);

Map<String, dynamic> _$ApiVoucherToJson(_ApiVoucher instance) =>
    <String, dynamic>{
      'id': instance.id,
      'code': instance.code,
      'description': instance.description,
      'type': instance.type,
      'value': instance.value,
      'max_discount': ?instance.maxDiscount,
      'min_fare': instance.minFare,
      'quota': instance.quota,
      'used_count': instance.usedCount,
      'starts_at': ?instance.startsAt?.toIso8601String(),
      'ends_at': ?instance.endsAt?.toIso8601String(),
      'is_active': instance.isActive,
      'discount': ?instance.discount,
    };

_ApiFareEstimate _$ApiFareEstimateFromJson(Map<String, dynamic> json) =>
    _ApiFareEstimate(
      baseFare: (json['base_fare'] as num?)?.toInt() ?? 0,
      distanceFare: (json['distance_fare'] as num?)?.toInt() ?? 0,
      subtotal: (json['subtotal'] as num?)?.toInt() ?? 0,
      platformFee: (json['platform_fee'] as num?)?.toInt() ?? 0,
      discount: (json['discount'] as num?)?.toInt() ?? 0,
      total: (json['total'] as num?)?.toInt() ?? 0,
      serviceType: json['service_type'] as String? ?? 'ojek',
      distanceMeters: (json['distance_meters'] as num?)?.toInt() ?? 0,
      currency: json['currency'] as String? ?? 'IDR',
      voucherCode: json['voucher_code'] as String?,
    );

Map<String, dynamic> _$ApiFareEstimateToJson(_ApiFareEstimate instance) =>
    <String, dynamic>{
      'base_fare': instance.baseFare,
      'distance_fare': instance.distanceFare,
      'subtotal': instance.subtotal,
      'platform_fee': instance.platformFee,
      'discount': instance.discount,
      'total': instance.total,
      'service_type': instance.serviceType,
      'distance_meters': instance.distanceMeters,
      'currency': instance.currency,
      'voucher_code': ?instance.voucherCode,
    };
