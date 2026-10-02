// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'api_models.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$ApiLocation {

 String get address; double get lat; double get lng;
/// Create a copy of ApiLocation
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ApiLocationCopyWith<ApiLocation> get copyWith => _$ApiLocationCopyWithImpl<ApiLocation>(this as ApiLocation, _$identity);

  /// Serializes this ApiLocation to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as ApiLocation;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is ApiLocation&&(identical(other.address, _this.address) || other.address == _this.address)&&(identical(other.lat, _this.lat) || other.lat == _this.lat)&&(identical(other.lng, _this.lng) || other.lng == _this.lng));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as ApiLocation;
  return Object.hash(runtimeType,_this.address,_this.lat,_this.lng);
}

@override
String toString() {
  final _this = this as ApiLocation;
  return 'ApiLocation(address: ${_this.address}, lat: ${_this.lat}, lng: ${_this.lng})';
}


}

/// @nodoc
abstract mixin class $ApiLocationCopyWith<$Res>  {
  factory $ApiLocationCopyWith(ApiLocation value, $Res Function(ApiLocation) _then) = _$ApiLocationCopyWithImpl;
@useResult
$Res call({
 String address, double lat, double lng
});




}
/// @nodoc
class _$ApiLocationCopyWithImpl<$Res>
    implements $ApiLocationCopyWith<$Res> {
  _$ApiLocationCopyWithImpl(this._self, this._then);

  final ApiLocation _self;
  final $Res Function(ApiLocation) _then;

/// Create a copy of ApiLocation
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? address = null,Object? lat = null,Object? lng = null,}) {
  return _then(ApiLocation(
address: null == address ? _self.address : address // ignore: cast_nullable_to_non_nullable
as String,lat: null == lat ? _self.lat : lat // ignore: cast_nullable_to_non_nullable
as double,lng: null == lng ? _self.lng : lng // ignore: cast_nullable_to_non_nullable
as double,
  ));
}

}


/// Adds pattern-matching-related methods to [ApiLocation].
extension ApiLocationPatterns on ApiLocation {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _ApiLocation value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _ApiLocation() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _ApiLocation value)  $default,){
final _that = this;
switch (_that) {
case _ApiLocation():
return $default(_that);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _ApiLocation value)?  $default,){
final _that = this;
switch (_that) {
case _ApiLocation() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String address,  double lat,  double lng)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _ApiLocation() when $default != null:
return $default(_that.address,_that.lat,_that.lng);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String address,  double lat,  double lng)  $default,) {final _that = this;
switch (_that) {
case _ApiLocation():
return $default(_that.address,_that.lat,_that.lng);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String address,  double lat,  double lng)?  $default,) {final _that = this;
switch (_that) {
case _ApiLocation() when $default != null:
return $default(_that.address,_that.lat,_that.lng);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _ApiLocation implements ApiLocation {
  const _ApiLocation({required this.address, required this.lat, required this.lng});
  factory _ApiLocation.fromJson(Map<String, dynamic> json) => _$ApiLocationFromJson(json);

@override final  String address;
@override final  double lat;
@override final  double lng;

/// Create a copy of ApiLocation
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$ApiLocationCopyWith<_ApiLocation> get copyWith => __$ApiLocationCopyWithImpl<_ApiLocation>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$ApiLocationToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _ApiLocation&&(identical(other.address, address) || other.address == address)&&(identical(other.lat, lat) || other.lat == lat)&&(identical(other.lng, lng) || other.lng == lng));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,address,lat,lng);
}

@override
String toString() {
    return 'ApiLocation(address: $address, lat: $lat, lng: $lng)';
}


}

/// @nodoc
abstract mixin class _$ApiLocationCopyWith<$Res> implements $ApiLocationCopyWith<$Res> {
  factory _$ApiLocationCopyWith(_ApiLocation value, $Res Function(_ApiLocation) _then) = __$ApiLocationCopyWithImpl;
@override @useResult
$Res call({
 String address, double lat, double lng
});




}
/// @nodoc
class __$ApiLocationCopyWithImpl<$Res>
    implements _$ApiLocationCopyWith<$Res> {
  __$ApiLocationCopyWithImpl(this._self, this._then);

  final _ApiLocation _self;
  final $Res Function(_ApiLocation) _then;

/// Create a copy of ApiLocation
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? address = null,Object? lat = null,Object? lng = null,}) {
  return _then(_ApiLocation(
address: null == address ? _self.address : address // ignore: cast_nullable_to_non_nullable
as String,lat: null == lat ? _self.lat : lat // ignore: cast_nullable_to_non_nullable
as double,lng: null == lng ? _self.lng : lng // ignore: cast_nullable_to_non_nullable
as double,
  ));
}


}


/// @nodoc
mixin _$ApiCustomerProfile {

 String get id; String get name; String get email; String get phone; String get status; int get balance; DateTime? get createdAt;
/// Create a copy of ApiCustomerProfile
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ApiCustomerProfileCopyWith<ApiCustomerProfile> get copyWith => _$ApiCustomerProfileCopyWithImpl<ApiCustomerProfile>(this as ApiCustomerProfile, _$identity);

  /// Serializes this ApiCustomerProfile to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as ApiCustomerProfile;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is ApiCustomerProfile&&(identical(other.id, _this.id) || other.id == _this.id)&&(identical(other.name, _this.name) || other.name == _this.name)&&(identical(other.email, _this.email) || other.email == _this.email)&&(identical(other.phone, _this.phone) || other.phone == _this.phone)&&(identical(other.status, _this.status) || other.status == _this.status)&&(identical(other.balance, _this.balance) || other.balance == _this.balance)&&(identical(other.createdAt, _this.createdAt) || other.createdAt == _this.createdAt));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as ApiCustomerProfile;
  return Object.hash(runtimeType,_this.id,_this.name,_this.email,_this.phone,_this.status,_this.balance,_this.createdAt);
}

@override
String toString() {
  final _this = this as ApiCustomerProfile;
  return 'ApiCustomerProfile(id: ${_this.id}, name: ${_this.name}, email: ${_this.email}, phone: ${_this.phone}, status: ${_this.status}, balance: ${_this.balance}, createdAt: ${_this.createdAt})';
}


}

/// @nodoc
abstract mixin class $ApiCustomerProfileCopyWith<$Res>  {
  factory $ApiCustomerProfileCopyWith(ApiCustomerProfile value, $Res Function(ApiCustomerProfile) _then) = _$ApiCustomerProfileCopyWithImpl;
@useResult
$Res call({
 String id, String name, String email, String phone, String status, int balance, DateTime? createdAt
});




}
/// @nodoc
class _$ApiCustomerProfileCopyWithImpl<$Res>
    implements $ApiCustomerProfileCopyWith<$Res> {
  _$ApiCustomerProfileCopyWithImpl(this._self, this._then);

  final ApiCustomerProfile _self;
  final $Res Function(ApiCustomerProfile) _then;

/// Create a copy of ApiCustomerProfile
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? id = null,Object? name = null,Object? email = null,Object? phone = null,Object? status = null,Object? balance = null,Object? createdAt = freezed,}) {
  return _then(ApiCustomerProfile(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,name: null == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String,email: null == email ? _self.email : email // ignore: cast_nullable_to_non_nullable
as String,phone: null == phone ? _self.phone : phone // ignore: cast_nullable_to_non_nullable
as String,status: null == status ? _self.status : status // ignore: cast_nullable_to_non_nullable
as String,balance: null == balance ? _self.balance : balance // ignore: cast_nullable_to_non_nullable
as int,createdAt: freezed == createdAt ? _self.createdAt : createdAt // ignore: cast_nullable_to_non_nullable
as DateTime?,
  ));
}

}


/// Adds pattern-matching-related methods to [ApiCustomerProfile].
extension ApiCustomerProfilePatterns on ApiCustomerProfile {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _ApiCustomerProfile value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _ApiCustomerProfile() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _ApiCustomerProfile value)  $default,){
final _that = this;
switch (_that) {
case _ApiCustomerProfile():
return $default(_that);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _ApiCustomerProfile value)?  $default,){
final _that = this;
switch (_that) {
case _ApiCustomerProfile() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String id,  String name,  String email,  String phone,  String status,  int balance,  DateTime? createdAt)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _ApiCustomerProfile() when $default != null:
return $default(_that.id,_that.name,_that.email,_that.phone,_that.status,_that.balance,_that.createdAt);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String id,  String name,  String email,  String phone,  String status,  int balance,  DateTime? createdAt)  $default,) {final _that = this;
switch (_that) {
case _ApiCustomerProfile():
return $default(_that.id,_that.name,_that.email,_that.phone,_that.status,_that.balance,_that.createdAt);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String id,  String name,  String email,  String phone,  String status,  int balance,  DateTime? createdAt)?  $default,) {final _that = this;
switch (_that) {
case _ApiCustomerProfile() when $default != null:
return $default(_that.id,_that.name,_that.email,_that.phone,_that.status,_that.balance,_that.createdAt);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _ApiCustomerProfile implements ApiCustomerProfile {
  const _ApiCustomerProfile({required this.id, required this.name, required this.email, required this.phone, required this.status, this.balance = 0, this.createdAt});
  factory _ApiCustomerProfile.fromJson(Map<String, dynamic> json) => _$ApiCustomerProfileFromJson(json);

@override final  String id;
@override final  String name;
@override final  String email;
@override final  String phone;
@override final  String status;
@override@JsonKey() final  int balance;
@override final  DateTime? createdAt;

/// Create a copy of ApiCustomerProfile
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$ApiCustomerProfileCopyWith<_ApiCustomerProfile> get copyWith => __$ApiCustomerProfileCopyWithImpl<_ApiCustomerProfile>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$ApiCustomerProfileToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _ApiCustomerProfile&&(identical(other.id, id) || other.id == id)&&(identical(other.name, name) || other.name == name)&&(identical(other.email, email) || other.email == email)&&(identical(other.phone, phone) || other.phone == phone)&&(identical(other.status, status) || other.status == status)&&(identical(other.balance, balance) || other.balance == balance)&&(identical(other.createdAt, createdAt) || other.createdAt == createdAt));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,id,name,email,phone,status,balance,createdAt);
}

@override
String toString() {
    return 'ApiCustomerProfile(id: $id, name: $name, email: $email, phone: $phone, status: $status, balance: $balance, createdAt: $createdAt)';
}


}

/// @nodoc
abstract mixin class _$ApiCustomerProfileCopyWith<$Res> implements $ApiCustomerProfileCopyWith<$Res> {
  factory _$ApiCustomerProfileCopyWith(_ApiCustomerProfile value, $Res Function(_ApiCustomerProfile) _then) = __$ApiCustomerProfileCopyWithImpl;
@override @useResult
$Res call({
 String id, String name, String email, String phone, String status, int balance, DateTime? createdAt
});




}
/// @nodoc
class __$ApiCustomerProfileCopyWithImpl<$Res>
    implements _$ApiCustomerProfileCopyWith<$Res> {
  __$ApiCustomerProfileCopyWithImpl(this._self, this._then);

  final _ApiCustomerProfile _self;
  final $Res Function(_ApiCustomerProfile) _then;

/// Create a copy of ApiCustomerProfile
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? id = null,Object? name = null,Object? email = null,Object? phone = null,Object? status = null,Object? balance = null,Object? createdAt = freezed,}) {
  return _then(_ApiCustomerProfile(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,name: null == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String,email: null == email ? _self.email : email // ignore: cast_nullable_to_non_nullable
as String,phone: null == phone ? _self.phone : phone // ignore: cast_nullable_to_non_nullable
as String,status: null == status ? _self.status : status // ignore: cast_nullable_to_non_nullable
as String,balance: null == balance ? _self.balance : balance // ignore: cast_nullable_to_non_nullable
as int,createdAt: freezed == createdAt ? _self.createdAt : createdAt // ignore: cast_nullable_to_non_nullable
as DateTime?,
  ));
}


}


/// @nodoc
mixin _$ApiAuthSession {

 ApiCustomerProfile get user; String get accessToken; String get refreshToken; int get expiresIn;
/// Create a copy of ApiAuthSession
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ApiAuthSessionCopyWith<ApiAuthSession> get copyWith => _$ApiAuthSessionCopyWithImpl<ApiAuthSession>(this as ApiAuthSession, _$identity);

  /// Serializes this ApiAuthSession to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as ApiAuthSession;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is ApiAuthSession&&(identical(other.user, _this.user) || other.user == _this.user)&&(identical(other.accessToken, _this.accessToken) || other.accessToken == _this.accessToken)&&(identical(other.refreshToken, _this.refreshToken) || other.refreshToken == _this.refreshToken)&&(identical(other.expiresIn, _this.expiresIn) || other.expiresIn == _this.expiresIn));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as ApiAuthSession;
  return Object.hash(runtimeType,_this.user,_this.accessToken,_this.refreshToken,_this.expiresIn);
}

@override
String toString() {
  final _this = this as ApiAuthSession;
  return 'ApiAuthSession(user: ${_this.user}, accessToken: ${_this.accessToken}, refreshToken: ${_this.refreshToken}, expiresIn: ${_this.expiresIn})';
}


}

/// @nodoc
abstract mixin class $ApiAuthSessionCopyWith<$Res>  {
  factory $ApiAuthSessionCopyWith(ApiAuthSession value, $Res Function(ApiAuthSession) _then) = _$ApiAuthSessionCopyWithImpl;
@useResult
$Res call({
 ApiCustomerProfile user, String accessToken, String refreshToken, int expiresIn
});


$ApiCustomerProfileCopyWith<$Res> get user;

}
/// @nodoc
class _$ApiAuthSessionCopyWithImpl<$Res>
    implements $ApiAuthSessionCopyWith<$Res> {
  _$ApiAuthSessionCopyWithImpl(this._self, this._then);

  final ApiAuthSession _self;
  final $Res Function(ApiAuthSession) _then;

/// Create a copy of ApiAuthSession
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? user = null,Object? accessToken = null,Object? refreshToken = null,Object? expiresIn = null,}) {
  return _then(ApiAuthSession(
user: null == user ? _self.user : user // ignore: cast_nullable_to_non_nullable
as ApiCustomerProfile,accessToken: null == accessToken ? _self.accessToken : accessToken // ignore: cast_nullable_to_non_nullable
as String,refreshToken: null == refreshToken ? _self.refreshToken : refreshToken // ignore: cast_nullable_to_non_nullable
as String,expiresIn: null == expiresIn ? _self.expiresIn : expiresIn // ignore: cast_nullable_to_non_nullable
as int,
  ));
}
/// Create a copy of ApiAuthSession
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$ApiCustomerProfileCopyWith<$Res> get user {
  
  return $ApiCustomerProfileCopyWith<$Res>(_self.user, (value) {
    return _then(_self.copyWith(user: value));
  });
}
}


/// Adds pattern-matching-related methods to [ApiAuthSession].
extension ApiAuthSessionPatterns on ApiAuthSession {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _ApiAuthSession value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _ApiAuthSession() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _ApiAuthSession value)  $default,){
final _that = this;
switch (_that) {
case _ApiAuthSession():
return $default(_that);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _ApiAuthSession value)?  $default,){
final _that = this;
switch (_that) {
case _ApiAuthSession() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( ApiCustomerProfile user,  String accessToken,  String refreshToken,  int expiresIn)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _ApiAuthSession() when $default != null:
return $default(_that.user,_that.accessToken,_that.refreshToken,_that.expiresIn);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( ApiCustomerProfile user,  String accessToken,  String refreshToken,  int expiresIn)  $default,) {final _that = this;
switch (_that) {
case _ApiAuthSession():
return $default(_that.user,_that.accessToken,_that.refreshToken,_that.expiresIn);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( ApiCustomerProfile user,  String accessToken,  String refreshToken,  int expiresIn)?  $default,) {final _that = this;
switch (_that) {
case _ApiAuthSession() when $default != null:
return $default(_that.user,_that.accessToken,_that.refreshToken,_that.expiresIn);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _ApiAuthSession implements ApiAuthSession {
  const _ApiAuthSession({required this.user, required this.accessToken, required this.refreshToken, required this.expiresIn});
  factory _ApiAuthSession.fromJson(Map<String, dynamic> json) => _$ApiAuthSessionFromJson(json);

@override final  ApiCustomerProfile user;
@override final  String accessToken;
@override final  String refreshToken;
@override final  int expiresIn;

/// Create a copy of ApiAuthSession
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$ApiAuthSessionCopyWith<_ApiAuthSession> get copyWith => __$ApiAuthSessionCopyWithImpl<_ApiAuthSession>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$ApiAuthSessionToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _ApiAuthSession&&(identical(other.user, user) || other.user == user)&&(identical(other.accessToken, accessToken) || other.accessToken == accessToken)&&(identical(other.refreshToken, refreshToken) || other.refreshToken == refreshToken)&&(identical(other.expiresIn, expiresIn) || other.expiresIn == expiresIn));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,user,accessToken,refreshToken,expiresIn);
}

@override
String toString() {
    return 'ApiAuthSession(user: $user, accessToken: $accessToken, refreshToken: $refreshToken, expiresIn: $expiresIn)';
}


}

/// @nodoc
abstract mixin class _$ApiAuthSessionCopyWith<$Res> implements $ApiAuthSessionCopyWith<$Res> {
  factory _$ApiAuthSessionCopyWith(_ApiAuthSession value, $Res Function(_ApiAuthSession) _then) = __$ApiAuthSessionCopyWithImpl;
@override @useResult
$Res call({
 ApiCustomerProfile user, String accessToken, String refreshToken, int expiresIn
});


@override $ApiCustomerProfileCopyWith<$Res> get user;

}
/// @nodoc
class __$ApiAuthSessionCopyWithImpl<$Res>
    implements _$ApiAuthSessionCopyWith<$Res> {
  __$ApiAuthSessionCopyWithImpl(this._self, this._then);

  final _ApiAuthSession _self;
  final $Res Function(_ApiAuthSession) _then;

/// Create a copy of ApiAuthSession
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? user = null,Object? accessToken = null,Object? refreshToken = null,Object? expiresIn = null,}) {
  return _then(_ApiAuthSession(
user: null == user ? _self.user : user // ignore: cast_nullable_to_non_nullable
as ApiCustomerProfile,accessToken: null == accessToken ? _self.accessToken : accessToken // ignore: cast_nullable_to_non_nullable
as String,refreshToken: null == refreshToken ? _self.refreshToken : refreshToken // ignore: cast_nullable_to_non_nullable
as String,expiresIn: null == expiresIn ? _self.expiresIn : expiresIn // ignore: cast_nullable_to_non_nullable
as int,
  ));
}

/// Create a copy of ApiAuthSession
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$ApiCustomerProfileCopyWith<$Res> get user {
  
  return $ApiCustomerProfileCopyWith<$Res>(_self.user, (value) {
    return _then(_self.copyWith(user: value));
  });
}
}


/// @nodoc
mixin _$ApiParty {

 String get id; String get name; String? get phone;
/// Create a copy of ApiParty
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ApiPartyCopyWith<ApiParty> get copyWith => _$ApiPartyCopyWithImpl<ApiParty>(this as ApiParty, _$identity);

  /// Serializes this ApiParty to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as ApiParty;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is ApiParty&&(identical(other.id, _this.id) || other.id == _this.id)&&(identical(other.name, _this.name) || other.name == _this.name)&&(identical(other.phone, _this.phone) || other.phone == _this.phone));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as ApiParty;
  return Object.hash(runtimeType,_this.id,_this.name,_this.phone);
}

@override
String toString() {
  final _this = this as ApiParty;
  return 'ApiParty(id: ${_this.id}, name: ${_this.name}, phone: ${_this.phone})';
}


}

/// @nodoc
abstract mixin class $ApiPartyCopyWith<$Res>  {
  factory $ApiPartyCopyWith(ApiParty value, $Res Function(ApiParty) _then) = _$ApiPartyCopyWithImpl;
@useResult
$Res call({
 String id, String name, String? phone
});




}
/// @nodoc
class _$ApiPartyCopyWithImpl<$Res>
    implements $ApiPartyCopyWith<$Res> {
  _$ApiPartyCopyWithImpl(this._self, this._then);

  final ApiParty _self;
  final $Res Function(ApiParty) _then;

/// Create a copy of ApiParty
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? id = null,Object? name = null,Object? phone = freezed,}) {
  return _then(ApiParty(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,name: null == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String,phone: freezed == phone ? _self.phone : phone // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}

}


/// Adds pattern-matching-related methods to [ApiParty].
extension ApiPartyPatterns on ApiParty {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _ApiParty value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _ApiParty() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _ApiParty value)  $default,){
final _that = this;
switch (_that) {
case _ApiParty():
return $default(_that);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _ApiParty value)?  $default,){
final _that = this;
switch (_that) {
case _ApiParty() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String id,  String name,  String? phone)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _ApiParty() when $default != null:
return $default(_that.id,_that.name,_that.phone);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String id,  String name,  String? phone)  $default,) {final _that = this;
switch (_that) {
case _ApiParty():
return $default(_that.id,_that.name,_that.phone);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String id,  String name,  String? phone)?  $default,) {final _that = this;
switch (_that) {
case _ApiParty() when $default != null:
return $default(_that.id,_that.name,_that.phone);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _ApiParty implements ApiParty {
  const _ApiParty({required this.id, required this.name, this.phone});
  factory _ApiParty.fromJson(Map<String, dynamic> json) => _$ApiPartyFromJson(json);

@override final  String id;
@override final  String name;
@override final  String? phone;

/// Create a copy of ApiParty
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$ApiPartyCopyWith<_ApiParty> get copyWith => __$ApiPartyCopyWithImpl<_ApiParty>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$ApiPartyToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _ApiParty&&(identical(other.id, id) || other.id == id)&&(identical(other.name, name) || other.name == name)&&(identical(other.phone, phone) || other.phone == phone));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,id,name,phone);
}

@override
String toString() {
    return 'ApiParty(id: $id, name: $name, phone: $phone)';
}


}

/// @nodoc
abstract mixin class _$ApiPartyCopyWith<$Res> implements $ApiPartyCopyWith<$Res> {
  factory _$ApiPartyCopyWith(_ApiParty value, $Res Function(_ApiParty) _then) = __$ApiPartyCopyWithImpl;
@override @useResult
$Res call({
 String id, String name, String? phone
});




}
/// @nodoc
class __$ApiPartyCopyWithImpl<$Res>
    implements _$ApiPartyCopyWith<$Res> {
  __$ApiPartyCopyWithImpl(this._self, this._then);

  final _ApiParty _self;
  final $Res Function(_ApiParty) _then;

/// Create a copy of ApiParty
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? id = null,Object? name = null,Object? phone = freezed,}) {
  return _then(_ApiParty(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,name: null == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String,phone: freezed == phone ? _self.phone : phone // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}


}


/// @nodoc
mixin _$ApiDriverSummary {

 String get id; String get name; String get phone; String get vehicleType; String get plateNumber; String get status; bool get isOnline;/// Rata-rata penilaian; `null` = belum ada penilaian. Diformat lewat `formatRating`.
 double? get rating; int get ratingCount;
/// Create a copy of ApiDriverSummary
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ApiDriverSummaryCopyWith<ApiDriverSummary> get copyWith => _$ApiDriverSummaryCopyWithImpl<ApiDriverSummary>(this as ApiDriverSummary, _$identity);

  /// Serializes this ApiDriverSummary to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as ApiDriverSummary;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is ApiDriverSummary&&(identical(other.id, _this.id) || other.id == _this.id)&&(identical(other.name, _this.name) || other.name == _this.name)&&(identical(other.phone, _this.phone) || other.phone == _this.phone)&&(identical(other.vehicleType, _this.vehicleType) || other.vehicleType == _this.vehicleType)&&(identical(other.plateNumber, _this.plateNumber) || other.plateNumber == _this.plateNumber)&&(identical(other.status, _this.status) || other.status == _this.status)&&(identical(other.isOnline, _this.isOnline) || other.isOnline == _this.isOnline)&&(identical(other.rating, _this.rating) || other.rating == _this.rating)&&(identical(other.ratingCount, _this.ratingCount) || other.ratingCount == _this.ratingCount));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as ApiDriverSummary;
  return Object.hash(runtimeType,_this.id,_this.name,_this.phone,_this.vehicleType,_this.plateNumber,_this.status,_this.isOnline,_this.rating,_this.ratingCount);
}

@override
String toString() {
  final _this = this as ApiDriverSummary;
  return 'ApiDriverSummary(id: ${_this.id}, name: ${_this.name}, phone: ${_this.phone}, vehicleType: ${_this.vehicleType}, plateNumber: ${_this.plateNumber}, status: ${_this.status}, isOnline: ${_this.isOnline}, rating: ${_this.rating}, ratingCount: ${_this.ratingCount})';
}


}

/// @nodoc
abstract mixin class $ApiDriverSummaryCopyWith<$Res>  {
  factory $ApiDriverSummaryCopyWith(ApiDriverSummary value, $Res Function(ApiDriverSummary) _then) = _$ApiDriverSummaryCopyWithImpl;
@useResult
$Res call({
 String id, String name, String phone, String vehicleType, String plateNumber, String status, bool isOnline, double? rating, int ratingCount
});




}
/// @nodoc
class _$ApiDriverSummaryCopyWithImpl<$Res>
    implements $ApiDriverSummaryCopyWith<$Res> {
  _$ApiDriverSummaryCopyWithImpl(this._self, this._then);

  final ApiDriverSummary _self;
  final $Res Function(ApiDriverSummary) _then;

/// Create a copy of ApiDriverSummary
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? id = null,Object? name = null,Object? phone = null,Object? vehicleType = null,Object? plateNumber = null,Object? status = null,Object? isOnline = null,Object? rating = freezed,Object? ratingCount = null,}) {
  return _then(ApiDriverSummary(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,name: null == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String,phone: null == phone ? _self.phone : phone // ignore: cast_nullable_to_non_nullable
as String,vehicleType: null == vehicleType ? _self.vehicleType : vehicleType // ignore: cast_nullable_to_non_nullable
as String,plateNumber: null == plateNumber ? _self.plateNumber : plateNumber // ignore: cast_nullable_to_non_nullable
as String,status: null == status ? _self.status : status // ignore: cast_nullable_to_non_nullable
as String,isOnline: null == isOnline ? _self.isOnline : isOnline // ignore: cast_nullable_to_non_nullable
as bool,rating: freezed == rating ? _self.rating : rating // ignore: cast_nullable_to_non_nullable
as double?,ratingCount: null == ratingCount ? _self.ratingCount : ratingCount // ignore: cast_nullable_to_non_nullable
as int,
  ));
}

}


/// Adds pattern-matching-related methods to [ApiDriverSummary].
extension ApiDriverSummaryPatterns on ApiDriverSummary {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _ApiDriverSummary value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _ApiDriverSummary() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _ApiDriverSummary value)  $default,){
final _that = this;
switch (_that) {
case _ApiDriverSummary():
return $default(_that);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _ApiDriverSummary value)?  $default,){
final _that = this;
switch (_that) {
case _ApiDriverSummary() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String id,  String name,  String phone,  String vehicleType,  String plateNumber,  String status,  bool isOnline,  double? rating,  int ratingCount)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _ApiDriverSummary() when $default != null:
return $default(_that.id,_that.name,_that.phone,_that.vehicleType,_that.plateNumber,_that.status,_that.isOnline,_that.rating,_that.ratingCount);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String id,  String name,  String phone,  String vehicleType,  String plateNumber,  String status,  bool isOnline,  double? rating,  int ratingCount)  $default,) {final _that = this;
switch (_that) {
case _ApiDriverSummary():
return $default(_that.id,_that.name,_that.phone,_that.vehicleType,_that.plateNumber,_that.status,_that.isOnline,_that.rating,_that.ratingCount);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String id,  String name,  String phone,  String vehicleType,  String plateNumber,  String status,  bool isOnline,  double? rating,  int ratingCount)?  $default,) {final _that = this;
switch (_that) {
case _ApiDriverSummary() when $default != null:
return $default(_that.id,_that.name,_that.phone,_that.vehicleType,_that.plateNumber,_that.status,_that.isOnline,_that.rating,_that.ratingCount);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _ApiDriverSummary implements ApiDriverSummary {
  const _ApiDriverSummary({required this.id, required this.name, this.phone = '', this.vehicleType = '', this.plateNumber = '', this.status = 'offline', this.isOnline = false, this.rating, this.ratingCount = 0});
  factory _ApiDriverSummary.fromJson(Map<String, dynamic> json) => _$ApiDriverSummaryFromJson(json);

@override final  String id;
@override final  String name;
@override@JsonKey() final  String phone;
@override@JsonKey() final  String vehicleType;
@override@JsonKey() final  String plateNumber;
@override@JsonKey() final  String status;
@override@JsonKey() final  bool isOnline;
/// Rata-rata penilaian; `null` = belum ada penilaian. Diformat lewat `formatRating`.
@override final  double? rating;
@override@JsonKey() final  int ratingCount;

/// Create a copy of ApiDriverSummary
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$ApiDriverSummaryCopyWith<_ApiDriverSummary> get copyWith => __$ApiDriverSummaryCopyWithImpl<_ApiDriverSummary>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$ApiDriverSummaryToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _ApiDriverSummary&&(identical(other.id, id) || other.id == id)&&(identical(other.name, name) || other.name == name)&&(identical(other.phone, phone) || other.phone == phone)&&(identical(other.vehicleType, vehicleType) || other.vehicleType == vehicleType)&&(identical(other.plateNumber, plateNumber) || other.plateNumber == plateNumber)&&(identical(other.status, status) || other.status == status)&&(identical(other.isOnline, isOnline) || other.isOnline == isOnline)&&(identical(other.rating, rating) || other.rating == rating)&&(identical(other.ratingCount, ratingCount) || other.ratingCount == ratingCount));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,id,name,phone,vehicleType,plateNumber,status,isOnline,rating,ratingCount);
}

@override
String toString() {
    return 'ApiDriverSummary(id: $id, name: $name, phone: $phone, vehicleType: $vehicleType, plateNumber: $plateNumber, status: $status, isOnline: $isOnline, rating: $rating, ratingCount: $ratingCount)';
}


}

/// @nodoc
abstract mixin class _$ApiDriverSummaryCopyWith<$Res> implements $ApiDriverSummaryCopyWith<$Res> {
  factory _$ApiDriverSummaryCopyWith(_ApiDriverSummary value, $Res Function(_ApiDriverSummary) _then) = __$ApiDriverSummaryCopyWithImpl;
@override @useResult
$Res call({
 String id, String name, String phone, String vehicleType, String plateNumber, String status, bool isOnline, double? rating, int ratingCount
});




}
/// @nodoc
class __$ApiDriverSummaryCopyWithImpl<$Res>
    implements _$ApiDriverSummaryCopyWith<$Res> {
  __$ApiDriverSummaryCopyWithImpl(this._self, this._then);

  final _ApiDriverSummary _self;
  final $Res Function(_ApiDriverSummary) _then;

/// Create a copy of ApiDriverSummary
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? id = null,Object? name = null,Object? phone = null,Object? vehicleType = null,Object? plateNumber = null,Object? status = null,Object? isOnline = null,Object? rating = freezed,Object? ratingCount = null,}) {
  return _then(_ApiDriverSummary(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,name: null == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String,phone: null == phone ? _self.phone : phone // ignore: cast_nullable_to_non_nullable
as String,vehicleType: null == vehicleType ? _self.vehicleType : vehicleType // ignore: cast_nullable_to_non_nullable
as String,plateNumber: null == plateNumber ? _self.plateNumber : plateNumber // ignore: cast_nullable_to_non_nullable
as String,status: null == status ? _self.status : status // ignore: cast_nullable_to_non_nullable
as String,isOnline: null == isOnline ? _self.isOnline : isOnline // ignore: cast_nullable_to_non_nullable
as bool,rating: freezed == rating ? _self.rating : rating // ignore: cast_nullable_to_non_nullable
as double?,ratingCount: null == ratingCount ? _self.ratingCount : ratingCount // ignore: cast_nullable_to_non_nullable
as int,
  ));
}


}


/// @nodoc
mixin _$ApiCancelInfo {

 String? get reason; String? get by; DateTime? get at;
/// Create a copy of ApiCancelInfo
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ApiCancelInfoCopyWith<ApiCancelInfo> get copyWith => _$ApiCancelInfoCopyWithImpl<ApiCancelInfo>(this as ApiCancelInfo, _$identity);

  /// Serializes this ApiCancelInfo to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as ApiCancelInfo;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is ApiCancelInfo&&(identical(other.reason, _this.reason) || other.reason == _this.reason)&&(identical(other.by, _this.by) || other.by == _this.by)&&(identical(other.at, _this.at) || other.at == _this.at));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as ApiCancelInfo;
  return Object.hash(runtimeType,_this.reason,_this.by,_this.at);
}

@override
String toString() {
  final _this = this as ApiCancelInfo;
  return 'ApiCancelInfo(reason: ${_this.reason}, by: ${_this.by}, at: ${_this.at})';
}


}

/// @nodoc
abstract mixin class $ApiCancelInfoCopyWith<$Res>  {
  factory $ApiCancelInfoCopyWith(ApiCancelInfo value, $Res Function(ApiCancelInfo) _then) = _$ApiCancelInfoCopyWithImpl;
@useResult
$Res call({
 String? reason, String? by, DateTime? at
});




}
/// @nodoc
class _$ApiCancelInfoCopyWithImpl<$Res>
    implements $ApiCancelInfoCopyWith<$Res> {
  _$ApiCancelInfoCopyWithImpl(this._self, this._then);

  final ApiCancelInfo _self;
  final $Res Function(ApiCancelInfo) _then;

/// Create a copy of ApiCancelInfo
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? reason = freezed,Object? by = freezed,Object? at = freezed,}) {
  return _then(ApiCancelInfo(
reason: freezed == reason ? _self.reason : reason // ignore: cast_nullable_to_non_nullable
as String?,by: freezed == by ? _self.by : by // ignore: cast_nullable_to_non_nullable
as String?,at: freezed == at ? _self.at : at // ignore: cast_nullable_to_non_nullable
as DateTime?,
  ));
}

}


/// Adds pattern-matching-related methods to [ApiCancelInfo].
extension ApiCancelInfoPatterns on ApiCancelInfo {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _ApiCancelInfo value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _ApiCancelInfo() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _ApiCancelInfo value)  $default,){
final _that = this;
switch (_that) {
case _ApiCancelInfo():
return $default(_that);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _ApiCancelInfo value)?  $default,){
final _that = this;
switch (_that) {
case _ApiCancelInfo() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String? reason,  String? by,  DateTime? at)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _ApiCancelInfo() when $default != null:
return $default(_that.reason,_that.by,_that.at);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String? reason,  String? by,  DateTime? at)  $default,) {final _that = this;
switch (_that) {
case _ApiCancelInfo():
return $default(_that.reason,_that.by,_that.at);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String? reason,  String? by,  DateTime? at)?  $default,) {final _that = this;
switch (_that) {
case _ApiCancelInfo() when $default != null:
return $default(_that.reason,_that.by,_that.at);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _ApiCancelInfo implements ApiCancelInfo {
  const _ApiCancelInfo({this.reason, this.by, this.at});
  factory _ApiCancelInfo.fromJson(Map<String, dynamic> json) => _$ApiCancelInfoFromJson(json);

@override final  String? reason;
@override final  String? by;
@override final  DateTime? at;

/// Create a copy of ApiCancelInfo
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$ApiCancelInfoCopyWith<_ApiCancelInfo> get copyWith => __$ApiCancelInfoCopyWithImpl<_ApiCancelInfo>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$ApiCancelInfoToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _ApiCancelInfo&&(identical(other.reason, reason) || other.reason == reason)&&(identical(other.by, by) || other.by == by)&&(identical(other.at, at) || other.at == at));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,reason,by,at);
}

@override
String toString() {
    return 'ApiCancelInfo(reason: $reason, by: $by, at: $at)';
}


}

/// @nodoc
abstract mixin class _$ApiCancelInfoCopyWith<$Res> implements $ApiCancelInfoCopyWith<$Res> {
  factory _$ApiCancelInfoCopyWith(_ApiCancelInfo value, $Res Function(_ApiCancelInfo) _then) = __$ApiCancelInfoCopyWithImpl;
@override @useResult
$Res call({
 String? reason, String? by, DateTime? at
});




}
/// @nodoc
class __$ApiCancelInfoCopyWithImpl<$Res>
    implements _$ApiCancelInfoCopyWith<$Res> {
  __$ApiCancelInfoCopyWithImpl(this._self, this._then);

  final _ApiCancelInfo _self;
  final $Res Function(_ApiCancelInfo) _then;

/// Create a copy of ApiCancelInfo
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? reason = freezed,Object? by = freezed,Object? at = freezed,}) {
  return _then(_ApiCancelInfo(
reason: freezed == reason ? _self.reason : reason // ignore: cast_nullable_to_non_nullable
as String?,by: freezed == by ? _self.by : by // ignore: cast_nullable_to_non_nullable
as String?,at: freezed == at ? _self.at : at // ignore: cast_nullable_to_non_nullable
as DateTime?,
  ));
}


}


/// @nodoc
mixin _$ApiOrderEvent {

 String get id;@OrderStatusConverter() OrderStatus? get fromStatus;@OrderStatusConverter() OrderStatus get toStatus; String get actorType; String? get actorId; String? get actorName; String? get note; DateTime get createdAt;
/// Create a copy of ApiOrderEvent
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ApiOrderEventCopyWith<ApiOrderEvent> get copyWith => _$ApiOrderEventCopyWithImpl<ApiOrderEvent>(this as ApiOrderEvent, _$identity);

  /// Serializes this ApiOrderEvent to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as ApiOrderEvent;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is ApiOrderEvent&&(identical(other.id, _this.id) || other.id == _this.id)&&(identical(other.fromStatus, _this.fromStatus) || other.fromStatus == _this.fromStatus)&&(identical(other.toStatus, _this.toStatus) || other.toStatus == _this.toStatus)&&(identical(other.actorType, _this.actorType) || other.actorType == _this.actorType)&&(identical(other.actorId, _this.actorId) || other.actorId == _this.actorId)&&(identical(other.actorName, _this.actorName) || other.actorName == _this.actorName)&&(identical(other.note, _this.note) || other.note == _this.note)&&(identical(other.createdAt, _this.createdAt) || other.createdAt == _this.createdAt));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as ApiOrderEvent;
  return Object.hash(runtimeType,_this.id,_this.fromStatus,_this.toStatus,_this.actorType,_this.actorId,_this.actorName,_this.note,_this.createdAt);
}

@override
String toString() {
  final _this = this as ApiOrderEvent;
  return 'ApiOrderEvent(id: ${_this.id}, fromStatus: ${_this.fromStatus}, toStatus: ${_this.toStatus}, actorType: ${_this.actorType}, actorId: ${_this.actorId}, actorName: ${_this.actorName}, note: ${_this.note}, createdAt: ${_this.createdAt})';
}


}

/// @nodoc
abstract mixin class $ApiOrderEventCopyWith<$Res>  {
  factory $ApiOrderEventCopyWith(ApiOrderEvent value, $Res Function(ApiOrderEvent) _then) = _$ApiOrderEventCopyWithImpl;
@useResult
$Res call({
 String id,@OrderStatusConverter() OrderStatus? fromStatus,@OrderStatusConverter() OrderStatus toStatus, String actorType, String? actorId, String? actorName, String? note, DateTime createdAt
});




}
/// @nodoc
class _$ApiOrderEventCopyWithImpl<$Res>
    implements $ApiOrderEventCopyWith<$Res> {
  _$ApiOrderEventCopyWithImpl(this._self, this._then);

  final ApiOrderEvent _self;
  final $Res Function(ApiOrderEvent) _then;

/// Create a copy of ApiOrderEvent
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? id = null,Object? fromStatus = freezed,Object? toStatus = null,Object? actorType = null,Object? actorId = freezed,Object? actorName = freezed,Object? note = freezed,Object? createdAt = null,}) {
  return _then(ApiOrderEvent(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,fromStatus: freezed == fromStatus ? _self.fromStatus : fromStatus // ignore: cast_nullable_to_non_nullable
as OrderStatus?,toStatus: null == toStatus ? _self.toStatus : toStatus // ignore: cast_nullable_to_non_nullable
as OrderStatus,actorType: null == actorType ? _self.actorType : actorType // ignore: cast_nullable_to_non_nullable
as String,actorId: freezed == actorId ? _self.actorId : actorId // ignore: cast_nullable_to_non_nullable
as String?,actorName: freezed == actorName ? _self.actorName : actorName // ignore: cast_nullable_to_non_nullable
as String?,note: freezed == note ? _self.note : note // ignore: cast_nullable_to_non_nullable
as String?,createdAt: null == createdAt ? _self.createdAt : createdAt // ignore: cast_nullable_to_non_nullable
as DateTime,
  ));
}

}


/// Adds pattern-matching-related methods to [ApiOrderEvent].
extension ApiOrderEventPatterns on ApiOrderEvent {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _ApiOrderEvent value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _ApiOrderEvent() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _ApiOrderEvent value)  $default,){
final _that = this;
switch (_that) {
case _ApiOrderEvent():
return $default(_that);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _ApiOrderEvent value)?  $default,){
final _that = this;
switch (_that) {
case _ApiOrderEvent() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String id, @OrderStatusConverter()  OrderStatus? fromStatus, @OrderStatusConverter()  OrderStatus toStatus,  String actorType,  String? actorId,  String? actorName,  String? note,  DateTime createdAt)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _ApiOrderEvent() when $default != null:
return $default(_that.id,_that.fromStatus,_that.toStatus,_that.actorType,_that.actorId,_that.actorName,_that.note,_that.createdAt);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String id, @OrderStatusConverter()  OrderStatus? fromStatus, @OrderStatusConverter()  OrderStatus toStatus,  String actorType,  String? actorId,  String? actorName,  String? note,  DateTime createdAt)  $default,) {final _that = this;
switch (_that) {
case _ApiOrderEvent():
return $default(_that.id,_that.fromStatus,_that.toStatus,_that.actorType,_that.actorId,_that.actorName,_that.note,_that.createdAt);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String id, @OrderStatusConverter()  OrderStatus? fromStatus, @OrderStatusConverter()  OrderStatus toStatus,  String actorType,  String? actorId,  String? actorName,  String? note,  DateTime createdAt)?  $default,) {final _that = this;
switch (_that) {
case _ApiOrderEvent() when $default != null:
return $default(_that.id,_that.fromStatus,_that.toStatus,_that.actorType,_that.actorId,_that.actorName,_that.note,_that.createdAt);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _ApiOrderEvent implements ApiOrderEvent {
  const _ApiOrderEvent({required this.id, @OrderStatusConverter() this.fromStatus, @OrderStatusConverter() required this.toStatus, required this.actorType, this.actorId, this.actorName, this.note, required this.createdAt});
  factory _ApiOrderEvent.fromJson(Map<String, dynamic> json) => _$ApiOrderEventFromJson(json);

@override final  String id;
@override@OrderStatusConverter() final  OrderStatus? fromStatus;
@override@OrderStatusConverter() final  OrderStatus toStatus;
@override final  String actorType;
@override final  String? actorId;
@override final  String? actorName;
@override final  String? note;
@override final  DateTime createdAt;

/// Create a copy of ApiOrderEvent
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$ApiOrderEventCopyWith<_ApiOrderEvent> get copyWith => __$ApiOrderEventCopyWithImpl<_ApiOrderEvent>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$ApiOrderEventToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _ApiOrderEvent&&(identical(other.id, id) || other.id == id)&&(identical(other.fromStatus, fromStatus) || other.fromStatus == fromStatus)&&(identical(other.toStatus, toStatus) || other.toStatus == toStatus)&&(identical(other.actorType, actorType) || other.actorType == actorType)&&(identical(other.actorId, actorId) || other.actorId == actorId)&&(identical(other.actorName, actorName) || other.actorName == actorName)&&(identical(other.note, note) || other.note == note)&&(identical(other.createdAt, createdAt) || other.createdAt == createdAt));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,id,fromStatus,toStatus,actorType,actorId,actorName,note,createdAt);
}

@override
String toString() {
    return 'ApiOrderEvent(id: $id, fromStatus: $fromStatus, toStatus: $toStatus, actorType: $actorType, actorId: $actorId, actorName: $actorName, note: $note, createdAt: $createdAt)';
}


}

/// @nodoc
abstract mixin class _$ApiOrderEventCopyWith<$Res> implements $ApiOrderEventCopyWith<$Res> {
  factory _$ApiOrderEventCopyWith(_ApiOrderEvent value, $Res Function(_ApiOrderEvent) _then) = __$ApiOrderEventCopyWithImpl;
@override @useResult
$Res call({
 String id,@OrderStatusConverter() OrderStatus? fromStatus,@OrderStatusConverter() OrderStatus toStatus, String actorType, String? actorId, String? actorName, String? note, DateTime createdAt
});




}
/// @nodoc
class __$ApiOrderEventCopyWithImpl<$Res>
    implements _$ApiOrderEventCopyWith<$Res> {
  __$ApiOrderEventCopyWithImpl(this._self, this._then);

  final _ApiOrderEvent _self;
  final $Res Function(_ApiOrderEvent) _then;

/// Create a copy of ApiOrderEvent
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? id = null,Object? fromStatus = freezed,Object? toStatus = null,Object? actorType = null,Object? actorId = freezed,Object? actorName = freezed,Object? note = freezed,Object? createdAt = null,}) {
  return _then(_ApiOrderEvent(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,fromStatus: freezed == fromStatus ? _self.fromStatus : fromStatus // ignore: cast_nullable_to_non_nullable
as OrderStatus?,toStatus: null == toStatus ? _self.toStatus : toStatus // ignore: cast_nullable_to_non_nullable
as OrderStatus,actorType: null == actorType ? _self.actorType : actorType // ignore: cast_nullable_to_non_nullable
as String,actorId: freezed == actorId ? _self.actorId : actorId // ignore: cast_nullable_to_non_nullable
as String?,actorName: freezed == actorName ? _self.actorName : actorName // ignore: cast_nullable_to_non_nullable
as String?,note: freezed == note ? _self.note : note // ignore: cast_nullable_to_non_nullable
as String?,createdAt: null == createdAt ? _self.createdAt : createdAt // ignore: cast_nullable_to_non_nullable
as DateTime,
  ));
}


}


/// @nodoc
mixin _$ApiOrderRating {

 String get orderId; int get stars; String? get comment; DateTime? get createdAt;
/// Create a copy of ApiOrderRating
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ApiOrderRatingCopyWith<ApiOrderRating> get copyWith => _$ApiOrderRatingCopyWithImpl<ApiOrderRating>(this as ApiOrderRating, _$identity);

  /// Serializes this ApiOrderRating to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as ApiOrderRating;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is ApiOrderRating&&(identical(other.orderId, _this.orderId) || other.orderId == _this.orderId)&&(identical(other.stars, _this.stars) || other.stars == _this.stars)&&(identical(other.comment, _this.comment) || other.comment == _this.comment)&&(identical(other.createdAt, _this.createdAt) || other.createdAt == _this.createdAt));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as ApiOrderRating;
  return Object.hash(runtimeType,_this.orderId,_this.stars,_this.comment,_this.createdAt);
}

@override
String toString() {
  final _this = this as ApiOrderRating;
  return 'ApiOrderRating(orderId: ${_this.orderId}, stars: ${_this.stars}, comment: ${_this.comment}, createdAt: ${_this.createdAt})';
}


}

/// @nodoc
abstract mixin class $ApiOrderRatingCopyWith<$Res>  {
  factory $ApiOrderRatingCopyWith(ApiOrderRating value, $Res Function(ApiOrderRating) _then) = _$ApiOrderRatingCopyWithImpl;
@useResult
$Res call({
 String orderId, int stars, String? comment, DateTime? createdAt
});




}
/// @nodoc
class _$ApiOrderRatingCopyWithImpl<$Res>
    implements $ApiOrderRatingCopyWith<$Res> {
  _$ApiOrderRatingCopyWithImpl(this._self, this._then);

  final ApiOrderRating _self;
  final $Res Function(ApiOrderRating) _then;

/// Create a copy of ApiOrderRating
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? orderId = null,Object? stars = null,Object? comment = freezed,Object? createdAt = freezed,}) {
  return _then(ApiOrderRating(
orderId: null == orderId ? _self.orderId : orderId // ignore: cast_nullable_to_non_nullable
as String,stars: null == stars ? _self.stars : stars // ignore: cast_nullable_to_non_nullable
as int,comment: freezed == comment ? _self.comment : comment // ignore: cast_nullable_to_non_nullable
as String?,createdAt: freezed == createdAt ? _self.createdAt : createdAt // ignore: cast_nullable_to_non_nullable
as DateTime?,
  ));
}

}


/// Adds pattern-matching-related methods to [ApiOrderRating].
extension ApiOrderRatingPatterns on ApiOrderRating {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _ApiOrderRating value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _ApiOrderRating() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _ApiOrderRating value)  $default,){
final _that = this;
switch (_that) {
case _ApiOrderRating():
return $default(_that);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _ApiOrderRating value)?  $default,){
final _that = this;
switch (_that) {
case _ApiOrderRating() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String orderId,  int stars,  String? comment,  DateTime? createdAt)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _ApiOrderRating() when $default != null:
return $default(_that.orderId,_that.stars,_that.comment,_that.createdAt);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String orderId,  int stars,  String? comment,  DateTime? createdAt)  $default,) {final _that = this;
switch (_that) {
case _ApiOrderRating():
return $default(_that.orderId,_that.stars,_that.comment,_that.createdAt);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String orderId,  int stars,  String? comment,  DateTime? createdAt)?  $default,) {final _that = this;
switch (_that) {
case _ApiOrderRating() when $default != null:
return $default(_that.orderId,_that.stars,_that.comment,_that.createdAt);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _ApiOrderRating implements ApiOrderRating {
  const _ApiOrderRating({required this.orderId, required this.stars, this.comment, this.createdAt});
  factory _ApiOrderRating.fromJson(Map<String, dynamic> json) => _$ApiOrderRatingFromJson(json);

@override final  String orderId;
@override final  int stars;
@override final  String? comment;
@override final  DateTime? createdAt;

/// Create a copy of ApiOrderRating
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$ApiOrderRatingCopyWith<_ApiOrderRating> get copyWith => __$ApiOrderRatingCopyWithImpl<_ApiOrderRating>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$ApiOrderRatingToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _ApiOrderRating&&(identical(other.orderId, orderId) || other.orderId == orderId)&&(identical(other.stars, stars) || other.stars == stars)&&(identical(other.comment, comment) || other.comment == comment)&&(identical(other.createdAt, createdAt) || other.createdAt == createdAt));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,orderId,stars,comment,createdAt);
}

@override
String toString() {
    return 'ApiOrderRating(orderId: $orderId, stars: $stars, comment: $comment, createdAt: $createdAt)';
}


}

/// @nodoc
abstract mixin class _$ApiOrderRatingCopyWith<$Res> implements $ApiOrderRatingCopyWith<$Res> {
  factory _$ApiOrderRatingCopyWith(_ApiOrderRating value, $Res Function(_ApiOrderRating) _then) = __$ApiOrderRatingCopyWithImpl;
@override @useResult
$Res call({
 String orderId, int stars, String? comment, DateTime? createdAt
});




}
/// @nodoc
class __$ApiOrderRatingCopyWithImpl<$Res>
    implements _$ApiOrderRatingCopyWith<$Res> {
  __$ApiOrderRatingCopyWithImpl(this._self, this._then);

  final _ApiOrderRating _self;
  final $Res Function(_ApiOrderRating) _then;

/// Create a copy of ApiOrderRating
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? orderId = null,Object? stars = null,Object? comment = freezed,Object? createdAt = freezed,}) {
  return _then(_ApiOrderRating(
orderId: null == orderId ? _self.orderId : orderId // ignore: cast_nullable_to_non_nullable
as String,stars: null == stars ? _self.stars : stars // ignore: cast_nullable_to_non_nullable
as int,comment: freezed == comment ? _self.comment : comment // ignore: cast_nullable_to_non_nullable
as String?,createdAt: freezed == createdAt ? _self.createdAt : createdAt // ignore: cast_nullable_to_non_nullable
as DateTime?,
  ));
}


}


/// @nodoc
mixin _$ApiOrder {

 String get id; String get code;@OrderStatusConverter() OrderStatus get status; String get serviceType; ApiParty? get customer; ApiDriverSummary? get driver; ApiLocation get pickup; ApiLocation get drop; int get distanceMeters; int get fare; int get discount; int get total; String? get voucherCode; String get paymentMethod;/// Penilaian penumpang untuk order ini; `null` = belum dinilai.
 ApiOrderRating? get rating; ApiCancelInfo? get cancel;@OrderStatusConverter() List<OrderStatus> get allowedNextStatuses; bool get canCancel; DateTime? get createdAt; DateTime? get updatedAt; List<ApiOrderEvent> get timeline;
/// Create a copy of ApiOrder
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ApiOrderCopyWith<ApiOrder> get copyWith => _$ApiOrderCopyWithImpl<ApiOrder>(this as ApiOrder, _$identity);

  /// Serializes this ApiOrder to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as ApiOrder;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is ApiOrder&&(identical(other.id, _this.id) || other.id == _this.id)&&(identical(other.code, _this.code) || other.code == _this.code)&&(identical(other.status, _this.status) || other.status == _this.status)&&(identical(other.serviceType, _this.serviceType) || other.serviceType == _this.serviceType)&&(identical(other.customer, _this.customer) || other.customer == _this.customer)&&(identical(other.driver, _this.driver) || other.driver == _this.driver)&&(identical(other.pickup, _this.pickup) || other.pickup == _this.pickup)&&(identical(other.drop, _this.drop) || other.drop == _this.drop)&&(identical(other.distanceMeters, _this.distanceMeters) || other.distanceMeters == _this.distanceMeters)&&(identical(other.fare, _this.fare) || other.fare == _this.fare)&&(identical(other.discount, _this.discount) || other.discount == _this.discount)&&(identical(other.total, _this.total) || other.total == _this.total)&&(identical(other.voucherCode, _this.voucherCode) || other.voucherCode == _this.voucherCode)&&(identical(other.paymentMethod, _this.paymentMethod) || other.paymentMethod == _this.paymentMethod)&&(identical(other.rating, _this.rating) || other.rating == _this.rating)&&(identical(other.cancel, _this.cancel) || other.cancel == _this.cancel)&&const DeepCollectionEquality().equals(other.allowedNextStatuses, _this.allowedNextStatuses)&&(identical(other.canCancel, _this.canCancel) || other.canCancel == _this.canCancel)&&(identical(other.createdAt, _this.createdAt) || other.createdAt == _this.createdAt)&&(identical(other.updatedAt, _this.updatedAt) || other.updatedAt == _this.updatedAt)&&const DeepCollectionEquality().equals(other.timeline, _this.timeline));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as ApiOrder;
  return Object.hashAll([runtimeType,_this.id,_this.code,_this.status,_this.serviceType,_this.customer,_this.driver,_this.pickup,_this.drop,_this.distanceMeters,_this.fare,_this.discount,_this.total,_this.voucherCode,_this.paymentMethod,_this.rating,_this.cancel,const DeepCollectionEquality().hash(_this.allowedNextStatuses),_this.canCancel,_this.createdAt,_this.updatedAt,const DeepCollectionEquality().hash(_this.timeline)]);
}

@override
String toString() {
  final _this = this as ApiOrder;
  return 'ApiOrder(id: ${_this.id}, code: ${_this.code}, status: ${_this.status}, serviceType: ${_this.serviceType}, customer: ${_this.customer}, driver: ${_this.driver}, pickup: ${_this.pickup}, drop: ${_this.drop}, distanceMeters: ${_this.distanceMeters}, fare: ${_this.fare}, discount: ${_this.discount}, total: ${_this.total}, voucherCode: ${_this.voucherCode}, paymentMethod: ${_this.paymentMethod}, rating: ${_this.rating}, cancel: ${_this.cancel}, allowedNextStatuses: ${_this.allowedNextStatuses}, canCancel: ${_this.canCancel}, createdAt: ${_this.createdAt}, updatedAt: ${_this.updatedAt}, timeline: ${_this.timeline})';
}


}

/// @nodoc
abstract mixin class $ApiOrderCopyWith<$Res>  {
  factory $ApiOrderCopyWith(ApiOrder value, $Res Function(ApiOrder) _then) = _$ApiOrderCopyWithImpl;
@useResult
$Res call({
 String id, String code,@OrderStatusConverter() OrderStatus status, String serviceType, ApiParty? customer, ApiDriverSummary? driver, ApiLocation pickup, ApiLocation drop, int distanceMeters, int fare, int discount, int total, String? voucherCode, String paymentMethod, ApiOrderRating? rating, ApiCancelInfo? cancel,@OrderStatusConverter() List<OrderStatus> allowedNextStatuses, bool canCancel, DateTime? createdAt, DateTime? updatedAt, List<ApiOrderEvent> timeline
});


$ApiPartyCopyWith<$Res>? get customer;$ApiDriverSummaryCopyWith<$Res>? get driver;$ApiLocationCopyWith<$Res> get pickup;$ApiLocationCopyWith<$Res> get drop;$ApiOrderRatingCopyWith<$Res>? get rating;$ApiCancelInfoCopyWith<$Res>? get cancel;

}
/// @nodoc
class _$ApiOrderCopyWithImpl<$Res>
    implements $ApiOrderCopyWith<$Res> {
  _$ApiOrderCopyWithImpl(this._self, this._then);

  final ApiOrder _self;
  final $Res Function(ApiOrder) _then;

/// Create a copy of ApiOrder
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? id = null,Object? code = null,Object? status = null,Object? serviceType = null,Object? customer = freezed,Object? driver = freezed,Object? pickup = null,Object? drop = null,Object? distanceMeters = null,Object? fare = null,Object? discount = null,Object? total = null,Object? voucherCode = freezed,Object? paymentMethod = null,Object? rating = freezed,Object? cancel = freezed,Object? allowedNextStatuses = null,Object? canCancel = null,Object? createdAt = freezed,Object? updatedAt = freezed,Object? timeline = null,}) {
  return _then(ApiOrder(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,code: null == code ? _self.code : code // ignore: cast_nullable_to_non_nullable
as String,status: null == status ? _self.status : status // ignore: cast_nullable_to_non_nullable
as OrderStatus,serviceType: null == serviceType ? _self.serviceType : serviceType // ignore: cast_nullable_to_non_nullable
as String,customer: freezed == customer ? _self.customer : customer // ignore: cast_nullable_to_non_nullable
as ApiParty?,driver: freezed == driver ? _self.driver : driver // ignore: cast_nullable_to_non_nullable
as ApiDriverSummary?,pickup: null == pickup ? _self.pickup : pickup // ignore: cast_nullable_to_non_nullable
as ApiLocation,drop: null == drop ? _self.drop : drop // ignore: cast_nullable_to_non_nullable
as ApiLocation,distanceMeters: null == distanceMeters ? _self.distanceMeters : distanceMeters // ignore: cast_nullable_to_non_nullable
as int,fare: null == fare ? _self.fare : fare // ignore: cast_nullable_to_non_nullable
as int,discount: null == discount ? _self.discount : discount // ignore: cast_nullable_to_non_nullable
as int,total: null == total ? _self.total : total // ignore: cast_nullable_to_non_nullable
as int,voucherCode: freezed == voucherCode ? _self.voucherCode : voucherCode // ignore: cast_nullable_to_non_nullable
as String?,paymentMethod: null == paymentMethod ? _self.paymentMethod : paymentMethod // ignore: cast_nullable_to_non_nullable
as String,rating: freezed == rating ? _self.rating : rating // ignore: cast_nullable_to_non_nullable
as ApiOrderRating?,cancel: freezed == cancel ? _self.cancel : cancel // ignore: cast_nullable_to_non_nullable
as ApiCancelInfo?,allowedNextStatuses: null == allowedNextStatuses ? _self.allowedNextStatuses : allowedNextStatuses // ignore: cast_nullable_to_non_nullable
as List<OrderStatus>,canCancel: null == canCancel ? _self.canCancel : canCancel // ignore: cast_nullable_to_non_nullable
as bool,createdAt: freezed == createdAt ? _self.createdAt : createdAt // ignore: cast_nullable_to_non_nullable
as DateTime?,updatedAt: freezed == updatedAt ? _self.updatedAt : updatedAt // ignore: cast_nullable_to_non_nullable
as DateTime?,timeline: null == timeline ? _self.timeline : timeline // ignore: cast_nullable_to_non_nullable
as List<ApiOrderEvent>,
  ));
}
/// Create a copy of ApiOrder
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$ApiPartyCopyWith<$Res>? get customer {
    if (_self.customer == null) {
    return null;
  }

  return $ApiPartyCopyWith<$Res>(_self.customer!, (value) {
    return _then(_self.copyWith(customer: value));
  });
}/// Create a copy of ApiOrder
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$ApiDriverSummaryCopyWith<$Res>? get driver {
    if (_self.driver == null) {
    return null;
  }

  return $ApiDriverSummaryCopyWith<$Res>(_self.driver!, (value) {
    return _then(_self.copyWith(driver: value));
  });
}/// Create a copy of ApiOrder
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$ApiLocationCopyWith<$Res> get pickup {
  
  return $ApiLocationCopyWith<$Res>(_self.pickup, (value) {
    return _then(_self.copyWith(pickup: value));
  });
}/// Create a copy of ApiOrder
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$ApiLocationCopyWith<$Res> get drop {
  
  return $ApiLocationCopyWith<$Res>(_self.drop, (value) {
    return _then(_self.copyWith(drop: value));
  });
}/// Create a copy of ApiOrder
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$ApiOrderRatingCopyWith<$Res>? get rating {
    if (_self.rating == null) {
    return null;
  }

  return $ApiOrderRatingCopyWith<$Res>(_self.rating!, (value) {
    return _then(_self.copyWith(rating: value));
  });
}/// Create a copy of ApiOrder
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$ApiCancelInfoCopyWith<$Res>? get cancel {
    if (_self.cancel == null) {
    return null;
  }

  return $ApiCancelInfoCopyWith<$Res>(_self.cancel!, (value) {
    return _then(_self.copyWith(cancel: value));
  });
}
}


/// Adds pattern-matching-related methods to [ApiOrder].
extension ApiOrderPatterns on ApiOrder {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _ApiOrder value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _ApiOrder() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _ApiOrder value)  $default,){
final _that = this;
switch (_that) {
case _ApiOrder():
return $default(_that);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _ApiOrder value)?  $default,){
final _that = this;
switch (_that) {
case _ApiOrder() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String id,  String code, @OrderStatusConverter()  OrderStatus status,  String serviceType,  ApiParty? customer,  ApiDriverSummary? driver,  ApiLocation pickup,  ApiLocation drop,  int distanceMeters,  int fare,  int discount,  int total,  String? voucherCode,  String paymentMethod,  ApiOrderRating? rating,  ApiCancelInfo? cancel, @OrderStatusConverter()  List<OrderStatus> allowedNextStatuses,  bool canCancel,  DateTime? createdAt,  DateTime? updatedAt,  List<ApiOrderEvent> timeline)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _ApiOrder() when $default != null:
return $default(_that.id,_that.code,_that.status,_that.serviceType,_that.customer,_that.driver,_that.pickup,_that.drop,_that.distanceMeters,_that.fare,_that.discount,_that.total,_that.voucherCode,_that.paymentMethod,_that.rating,_that.cancel,_that.allowedNextStatuses,_that.canCancel,_that.createdAt,_that.updatedAt,_that.timeline);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String id,  String code, @OrderStatusConverter()  OrderStatus status,  String serviceType,  ApiParty? customer,  ApiDriverSummary? driver,  ApiLocation pickup,  ApiLocation drop,  int distanceMeters,  int fare,  int discount,  int total,  String? voucherCode,  String paymentMethod,  ApiOrderRating? rating,  ApiCancelInfo? cancel, @OrderStatusConverter()  List<OrderStatus> allowedNextStatuses,  bool canCancel,  DateTime? createdAt,  DateTime? updatedAt,  List<ApiOrderEvent> timeline)  $default,) {final _that = this;
switch (_that) {
case _ApiOrder():
return $default(_that.id,_that.code,_that.status,_that.serviceType,_that.customer,_that.driver,_that.pickup,_that.drop,_that.distanceMeters,_that.fare,_that.discount,_that.total,_that.voucherCode,_that.paymentMethod,_that.rating,_that.cancel,_that.allowedNextStatuses,_that.canCancel,_that.createdAt,_that.updatedAt,_that.timeline);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String id,  String code, @OrderStatusConverter()  OrderStatus status,  String serviceType,  ApiParty? customer,  ApiDriverSummary? driver,  ApiLocation pickup,  ApiLocation drop,  int distanceMeters,  int fare,  int discount,  int total,  String? voucherCode,  String paymentMethod,  ApiOrderRating? rating,  ApiCancelInfo? cancel, @OrderStatusConverter()  List<OrderStatus> allowedNextStatuses,  bool canCancel,  DateTime? createdAt,  DateTime? updatedAt,  List<ApiOrderEvent> timeline)?  $default,) {final _that = this;
switch (_that) {
case _ApiOrder() when $default != null:
return $default(_that.id,_that.code,_that.status,_that.serviceType,_that.customer,_that.driver,_that.pickup,_that.drop,_that.distanceMeters,_that.fare,_that.discount,_that.total,_that.voucherCode,_that.paymentMethod,_that.rating,_that.cancel,_that.allowedNextStatuses,_that.canCancel,_that.createdAt,_that.updatedAt,_that.timeline);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _ApiOrder implements ApiOrder {
  const _ApiOrder({required this.id, required this.code, @OrderStatusConverter() required this.status, required this.serviceType, this.customer, this.driver, required this.pickup, required this.drop, this.distanceMeters = 0, this.fare = 0, this.discount = 0, this.total = 0, this.voucherCode, this.paymentMethod = 'cash', this.rating, this.cancel, @OrderStatusConverter()  List<OrderStatus> allowedNextStatuses = const [], this.canCancel = false, this.createdAt, this.updatedAt,  List<ApiOrderEvent> timeline = const []}): _allowedNextStatuses = allowedNextStatuses,_timeline = timeline;
  factory _ApiOrder.fromJson(Map<String, dynamic> json) => _$ApiOrderFromJson(json);

@override final  String id;
@override final  String code;
@override@OrderStatusConverter() final  OrderStatus status;
@override final  String serviceType;
@override final  ApiParty? customer;
@override final  ApiDriverSummary? driver;
@override final  ApiLocation pickup;
@override final  ApiLocation drop;
@override@JsonKey() final  int distanceMeters;
@override@JsonKey() final  int fare;
@override@JsonKey() final  int discount;
@override@JsonKey() final  int total;
@override final  String? voucherCode;
@override@JsonKey() final  String paymentMethod;
/// Penilaian penumpang untuk order ini; `null` = belum dinilai.
@override final  ApiOrderRating? rating;
@override final  ApiCancelInfo? cancel;
 final  List<OrderStatus> _allowedNextStatuses;
@override@JsonKey()@OrderStatusConverter() List<OrderStatus> get allowedNextStatuses {
  if (_allowedNextStatuses is EqualUnmodifiableListView) return _allowedNextStatuses;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_allowedNextStatuses);
}

@override@JsonKey() final  bool canCancel;
@override final  DateTime? createdAt;
@override final  DateTime? updatedAt;
 final  List<ApiOrderEvent> _timeline;
@override@JsonKey() List<ApiOrderEvent> get timeline {
  if (_timeline is EqualUnmodifiableListView) return _timeline;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_timeline);
}


/// Create a copy of ApiOrder
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$ApiOrderCopyWith<_ApiOrder> get copyWith => __$ApiOrderCopyWithImpl<_ApiOrder>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$ApiOrderToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _ApiOrder&&(identical(other.id, id) || other.id == id)&&(identical(other.code, code) || other.code == code)&&(identical(other.status, status) || other.status == status)&&(identical(other.serviceType, serviceType) || other.serviceType == serviceType)&&(identical(other.customer, customer) || other.customer == customer)&&(identical(other.driver, driver) || other.driver == driver)&&(identical(other.pickup, pickup) || other.pickup == pickup)&&(identical(other.drop, drop) || other.drop == drop)&&(identical(other.distanceMeters, distanceMeters) || other.distanceMeters == distanceMeters)&&(identical(other.fare, fare) || other.fare == fare)&&(identical(other.discount, discount) || other.discount == discount)&&(identical(other.total, total) || other.total == total)&&(identical(other.voucherCode, voucherCode) || other.voucherCode == voucherCode)&&(identical(other.paymentMethod, paymentMethod) || other.paymentMethod == paymentMethod)&&(identical(other.rating, rating) || other.rating == rating)&&(identical(other.cancel, cancel) || other.cancel == cancel)&&const DeepCollectionEquality().equals(other.allowedNextStatuses, _allowedNextStatuses)&&(identical(other.canCancel, canCancel) || other.canCancel == canCancel)&&(identical(other.createdAt, createdAt) || other.createdAt == createdAt)&&(identical(other.updatedAt, updatedAt) || other.updatedAt == updatedAt)&&const DeepCollectionEquality().equals(other.timeline, _timeline));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hashAll([runtimeType,id,code,status,serviceType,customer,driver,pickup,drop,distanceMeters,fare,discount,total,voucherCode,paymentMethod,rating,cancel,const DeepCollectionEquality().hash(_allowedNextStatuses),canCancel,createdAt,updatedAt,const DeepCollectionEquality().hash(_timeline)]);
}

@override
String toString() {
    return 'ApiOrder(id: $id, code: $code, status: $status, serviceType: $serviceType, customer: $customer, driver: $driver, pickup: $pickup, drop: $drop, distanceMeters: $distanceMeters, fare: $fare, discount: $discount, total: $total, voucherCode: $voucherCode, paymentMethod: $paymentMethod, rating: $rating, cancel: $cancel, allowedNextStatuses: $allowedNextStatuses, canCancel: $canCancel, createdAt: $createdAt, updatedAt: $updatedAt, timeline: $timeline)';
}


}

/// @nodoc
abstract mixin class _$ApiOrderCopyWith<$Res> implements $ApiOrderCopyWith<$Res> {
  factory _$ApiOrderCopyWith(_ApiOrder value, $Res Function(_ApiOrder) _then) = __$ApiOrderCopyWithImpl;
@override @useResult
$Res call({
 String id, String code,@OrderStatusConverter() OrderStatus status, String serviceType, ApiParty? customer, ApiDriverSummary? driver, ApiLocation pickup, ApiLocation drop, int distanceMeters, int fare, int discount, int total, String? voucherCode, String paymentMethod, ApiOrderRating? rating, ApiCancelInfo? cancel,@OrderStatusConverter() List<OrderStatus> allowedNextStatuses, bool canCancel, DateTime? createdAt, DateTime? updatedAt, List<ApiOrderEvent> timeline
});


@override $ApiPartyCopyWith<$Res>? get customer;@override $ApiDriverSummaryCopyWith<$Res>? get driver;@override $ApiLocationCopyWith<$Res> get pickup;@override $ApiLocationCopyWith<$Res> get drop;@override $ApiOrderRatingCopyWith<$Res>? get rating;@override $ApiCancelInfoCopyWith<$Res>? get cancel;

}
/// @nodoc
class __$ApiOrderCopyWithImpl<$Res>
    implements _$ApiOrderCopyWith<$Res> {
  __$ApiOrderCopyWithImpl(this._self, this._then);

  final _ApiOrder _self;
  final $Res Function(_ApiOrder) _then;

/// Create a copy of ApiOrder
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? id = null,Object? code = null,Object? status = null,Object? serviceType = null,Object? customer = freezed,Object? driver = freezed,Object? pickup = null,Object? drop = null,Object? distanceMeters = null,Object? fare = null,Object? discount = null,Object? total = null,Object? voucherCode = freezed,Object? paymentMethod = null,Object? rating = freezed,Object? cancel = freezed,Object? allowedNextStatuses = null,Object? canCancel = null,Object? createdAt = freezed,Object? updatedAt = freezed,Object? timeline = null,}) {
  return _then(_ApiOrder(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,code: null == code ? _self.code : code // ignore: cast_nullable_to_non_nullable
as String,status: null == status ? _self.status : status // ignore: cast_nullable_to_non_nullable
as OrderStatus,serviceType: null == serviceType ? _self.serviceType : serviceType // ignore: cast_nullable_to_non_nullable
as String,customer: freezed == customer ? _self.customer : customer // ignore: cast_nullable_to_non_nullable
as ApiParty?,driver: freezed == driver ? _self.driver : driver // ignore: cast_nullable_to_non_nullable
as ApiDriverSummary?,pickup: null == pickup ? _self.pickup : pickup // ignore: cast_nullable_to_non_nullable
as ApiLocation,drop: null == drop ? _self.drop : drop // ignore: cast_nullable_to_non_nullable
as ApiLocation,distanceMeters: null == distanceMeters ? _self.distanceMeters : distanceMeters // ignore: cast_nullable_to_non_nullable
as int,fare: null == fare ? _self.fare : fare // ignore: cast_nullable_to_non_nullable
as int,discount: null == discount ? _self.discount : discount // ignore: cast_nullable_to_non_nullable
as int,total: null == total ? _self.total : total // ignore: cast_nullable_to_non_nullable
as int,voucherCode: freezed == voucherCode ? _self.voucherCode : voucherCode // ignore: cast_nullable_to_non_nullable
as String?,paymentMethod: null == paymentMethod ? _self.paymentMethod : paymentMethod // ignore: cast_nullable_to_non_nullable
as String,rating: freezed == rating ? _self.rating : rating // ignore: cast_nullable_to_non_nullable
as ApiOrderRating?,cancel: freezed == cancel ? _self.cancel : cancel // ignore: cast_nullable_to_non_nullable
as ApiCancelInfo?,allowedNextStatuses: null == allowedNextStatuses ? _self._allowedNextStatuses : allowedNextStatuses // ignore: cast_nullable_to_non_nullable
as List<OrderStatus>,canCancel: null == canCancel ? _self.canCancel : canCancel // ignore: cast_nullable_to_non_nullable
as bool,createdAt: freezed == createdAt ? _self.createdAt : createdAt // ignore: cast_nullable_to_non_nullable
as DateTime?,updatedAt: freezed == updatedAt ? _self.updatedAt : updatedAt // ignore: cast_nullable_to_non_nullable
as DateTime?,timeline: null == timeline ? _self._timeline : timeline // ignore: cast_nullable_to_non_nullable
as List<ApiOrderEvent>,
  ));
}

/// Create a copy of ApiOrder
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$ApiPartyCopyWith<$Res>? get customer {
    if (_self.customer == null) {
    return null;
  }

  return $ApiPartyCopyWith<$Res>(_self.customer!, (value) {
    return _then(_self.copyWith(customer: value));
  });
}/// Create a copy of ApiOrder
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$ApiDriverSummaryCopyWith<$Res>? get driver {
    if (_self.driver == null) {
    return null;
  }

  return $ApiDriverSummaryCopyWith<$Res>(_self.driver!, (value) {
    return _then(_self.copyWith(driver: value));
  });
}/// Create a copy of ApiOrder
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$ApiLocationCopyWith<$Res> get pickup {
  
  return $ApiLocationCopyWith<$Res>(_self.pickup, (value) {
    return _then(_self.copyWith(pickup: value));
  });
}/// Create a copy of ApiOrder
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$ApiLocationCopyWith<$Res> get drop {
  
  return $ApiLocationCopyWith<$Res>(_self.drop, (value) {
    return _then(_self.copyWith(drop: value));
  });
}/// Create a copy of ApiOrder
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$ApiOrderRatingCopyWith<$Res>? get rating {
    if (_self.rating == null) {
    return null;
  }

  return $ApiOrderRatingCopyWith<$Res>(_self.rating!, (value) {
    return _then(_self.copyWith(rating: value));
  });
}/// Create a copy of ApiOrder
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$ApiCancelInfoCopyWith<$Res>? get cancel {
    if (_self.cancel == null) {
    return null;
  }

  return $ApiCancelInfoCopyWith<$Res>(_self.cancel!, (value) {
    return _then(_self.copyWith(cancel: value));
  });
}
}


/// @nodoc
mixin _$ApiRoutePoint {

 double get lat; double get lng;
/// Create a copy of ApiRoutePoint
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ApiRoutePointCopyWith<ApiRoutePoint> get copyWith => _$ApiRoutePointCopyWithImpl<ApiRoutePoint>(this as ApiRoutePoint, _$identity);

  /// Serializes this ApiRoutePoint to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as ApiRoutePoint;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is ApiRoutePoint&&(identical(other.lat, _this.lat) || other.lat == _this.lat)&&(identical(other.lng, _this.lng) || other.lng == _this.lng));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as ApiRoutePoint;
  return Object.hash(runtimeType,_this.lat,_this.lng);
}

@override
String toString() {
  final _this = this as ApiRoutePoint;
  return 'ApiRoutePoint(lat: ${_this.lat}, lng: ${_this.lng})';
}


}

/// @nodoc
abstract mixin class $ApiRoutePointCopyWith<$Res>  {
  factory $ApiRoutePointCopyWith(ApiRoutePoint value, $Res Function(ApiRoutePoint) _then) = _$ApiRoutePointCopyWithImpl;
@useResult
$Res call({
 double lat, double lng
});




}
/// @nodoc
class _$ApiRoutePointCopyWithImpl<$Res>
    implements $ApiRoutePointCopyWith<$Res> {
  _$ApiRoutePointCopyWithImpl(this._self, this._then);

  final ApiRoutePoint _self;
  final $Res Function(ApiRoutePoint) _then;

/// Create a copy of ApiRoutePoint
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? lat = null,Object? lng = null,}) {
  return _then(ApiRoutePoint(
lat: null == lat ? _self.lat : lat // ignore: cast_nullable_to_non_nullable
as double,lng: null == lng ? _self.lng : lng // ignore: cast_nullable_to_non_nullable
as double,
  ));
}

}


/// Adds pattern-matching-related methods to [ApiRoutePoint].
extension ApiRoutePointPatterns on ApiRoutePoint {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _ApiRoutePoint value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _ApiRoutePoint() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _ApiRoutePoint value)  $default,){
final _that = this;
switch (_that) {
case _ApiRoutePoint():
return $default(_that);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _ApiRoutePoint value)?  $default,){
final _that = this;
switch (_that) {
case _ApiRoutePoint() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( double lat,  double lng)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _ApiRoutePoint() when $default != null:
return $default(_that.lat,_that.lng);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( double lat,  double lng)  $default,) {final _that = this;
switch (_that) {
case _ApiRoutePoint():
return $default(_that.lat,_that.lng);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( double lat,  double lng)?  $default,) {final _that = this;
switch (_that) {
case _ApiRoutePoint() when $default != null:
return $default(_that.lat,_that.lng);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _ApiRoutePoint implements ApiRoutePoint {
  const _ApiRoutePoint({required this.lat, required this.lng});
  factory _ApiRoutePoint.fromJson(Map<String, dynamic> json) => _$ApiRoutePointFromJson(json);

@override final  double lat;
@override final  double lng;

/// Create a copy of ApiRoutePoint
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$ApiRoutePointCopyWith<_ApiRoutePoint> get copyWith => __$ApiRoutePointCopyWithImpl<_ApiRoutePoint>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$ApiRoutePointToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _ApiRoutePoint&&(identical(other.lat, lat) || other.lat == lat)&&(identical(other.lng, lng) || other.lng == lng));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,lat,lng);
}

@override
String toString() {
    return 'ApiRoutePoint(lat: $lat, lng: $lng)';
}


}

/// @nodoc
abstract mixin class _$ApiRoutePointCopyWith<$Res> implements $ApiRoutePointCopyWith<$Res> {
  factory _$ApiRoutePointCopyWith(_ApiRoutePoint value, $Res Function(_ApiRoutePoint) _then) = __$ApiRoutePointCopyWithImpl;
@override @useResult
$Res call({
 double lat, double lng
});




}
/// @nodoc
class __$ApiRoutePointCopyWithImpl<$Res>
    implements _$ApiRoutePointCopyWith<$Res> {
  __$ApiRoutePointCopyWithImpl(this._self, this._then);

  final _ApiRoutePoint _self;
  final $Res Function(_ApiRoutePoint) _then;

/// Create a copy of ApiRoutePoint
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? lat = null,Object? lng = null,}) {
  return _then(_ApiRoutePoint(
lat: null == lat ? _self.lat : lat // ignore: cast_nullable_to_non_nullable
as double,lng: null == lng ? _self.lng : lng // ignore: cast_nullable_to_non_nullable
as double,
  ));
}


}


/// @nodoc
mixin _$ApiRouteGeometry {

 String get type; List<List<double>> get coordinates;
/// Create a copy of ApiRouteGeometry
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ApiRouteGeometryCopyWith<ApiRouteGeometry> get copyWith => _$ApiRouteGeometryCopyWithImpl<ApiRouteGeometry>(this as ApiRouteGeometry, _$identity);

  /// Serializes this ApiRouteGeometry to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as ApiRouteGeometry;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is ApiRouteGeometry&&(identical(other.type, _this.type) || other.type == _this.type)&&const DeepCollectionEquality().equals(other.coordinates, _this.coordinates));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as ApiRouteGeometry;
  return Object.hash(runtimeType,_this.type,const DeepCollectionEquality().hash(_this.coordinates));
}

@override
String toString() {
  final _this = this as ApiRouteGeometry;
  return 'ApiRouteGeometry(type: ${_this.type}, coordinates: ${_this.coordinates})';
}


}

/// @nodoc
abstract mixin class $ApiRouteGeometryCopyWith<$Res>  {
  factory $ApiRouteGeometryCopyWith(ApiRouteGeometry value, $Res Function(ApiRouteGeometry) _then) = _$ApiRouteGeometryCopyWithImpl;
@useResult
$Res call({
 String type, List<List<double>> coordinates
});




}
/// @nodoc
class _$ApiRouteGeometryCopyWithImpl<$Res>
    implements $ApiRouteGeometryCopyWith<$Res> {
  _$ApiRouteGeometryCopyWithImpl(this._self, this._then);

  final ApiRouteGeometry _self;
  final $Res Function(ApiRouteGeometry) _then;

/// Create a copy of ApiRouteGeometry
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? type = null,Object? coordinates = null,}) {
  return _then(ApiRouteGeometry(
type: null == type ? _self.type : type // ignore: cast_nullable_to_non_nullable
as String,coordinates: null == coordinates ? _self.coordinates : coordinates // ignore: cast_nullable_to_non_nullable
as List<List<double>>,
  ));
}

}


/// Adds pattern-matching-related methods to [ApiRouteGeometry].
extension ApiRouteGeometryPatterns on ApiRouteGeometry {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _ApiRouteGeometry value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _ApiRouteGeometry() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _ApiRouteGeometry value)  $default,){
final _that = this;
switch (_that) {
case _ApiRouteGeometry():
return $default(_that);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _ApiRouteGeometry value)?  $default,){
final _that = this;
switch (_that) {
case _ApiRouteGeometry() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String type,  List<List<double>> coordinates)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _ApiRouteGeometry() when $default != null:
return $default(_that.type,_that.coordinates);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String type,  List<List<double>> coordinates)  $default,) {final _that = this;
switch (_that) {
case _ApiRouteGeometry():
return $default(_that.type,_that.coordinates);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String type,  List<List<double>> coordinates)?  $default,) {final _that = this;
switch (_that) {
case _ApiRouteGeometry() when $default != null:
return $default(_that.type,_that.coordinates);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _ApiRouteGeometry implements ApiRouteGeometry {
  const _ApiRouteGeometry({this.type = 'LineString',  List<List<double>> coordinates = const []}): _coordinates = coordinates;
  factory _ApiRouteGeometry.fromJson(Map<String, dynamic> json) => _$ApiRouteGeometryFromJson(json);

@override@JsonKey() final  String type;
 final  List<List<double>> _coordinates;
@override@JsonKey() List<List<double>> get coordinates {
  if (_coordinates is EqualUnmodifiableListView) return _coordinates;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_coordinates);
}


/// Create a copy of ApiRouteGeometry
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$ApiRouteGeometryCopyWith<_ApiRouteGeometry> get copyWith => __$ApiRouteGeometryCopyWithImpl<_ApiRouteGeometry>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$ApiRouteGeometryToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _ApiRouteGeometry&&(identical(other.type, type) || other.type == type)&&const DeepCollectionEquality().equals(other.coordinates, _coordinates));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,type,const DeepCollectionEquality().hash(_coordinates));
}

@override
String toString() {
    return 'ApiRouteGeometry(type: $type, coordinates: $coordinates)';
}


}

/// @nodoc
abstract mixin class _$ApiRouteGeometryCopyWith<$Res> implements $ApiRouteGeometryCopyWith<$Res> {
  factory _$ApiRouteGeometryCopyWith(_ApiRouteGeometry value, $Res Function(_ApiRouteGeometry) _then) = __$ApiRouteGeometryCopyWithImpl;
@override @useResult
$Res call({
 String type, List<List<double>> coordinates
});




}
/// @nodoc
class __$ApiRouteGeometryCopyWithImpl<$Res>
    implements _$ApiRouteGeometryCopyWith<$Res> {
  __$ApiRouteGeometryCopyWithImpl(this._self, this._then);

  final _ApiRouteGeometry _self;
  final $Res Function(_ApiRouteGeometry) _then;

/// Create a copy of ApiRouteGeometry
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? type = null,Object? coordinates = null,}) {
  return _then(_ApiRouteGeometry(
type: null == type ? _self.type : type // ignore: cast_nullable_to_non_nullable
as String,coordinates: null == coordinates ? _self._coordinates : coordinates // ignore: cast_nullable_to_non_nullable
as List<List<double>>,
  ));
}


}


/// @nodoc
mixin _$ApiRoute {

 String get orderId;@OrderStatusConverter() OrderStatus get status;@RouteLegConverter() RouteLeg get leg; String get label;@RouteProviderConverter() RouteProvider get provider; ApiRoutePoint get origin; ApiRoutePoint get destination; int get distanceMeters; int get durationSeconds; DateTime? get computedAt; bool get cached; List<ApiRoutePoint>? get points; ApiRouteGeometry? get geometry;
/// Create a copy of ApiRoute
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ApiRouteCopyWith<ApiRoute> get copyWith => _$ApiRouteCopyWithImpl<ApiRoute>(this as ApiRoute, _$identity);

  /// Serializes this ApiRoute to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as ApiRoute;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is ApiRoute&&(identical(other.orderId, _this.orderId) || other.orderId == _this.orderId)&&(identical(other.status, _this.status) || other.status == _this.status)&&(identical(other.leg, _this.leg) || other.leg == _this.leg)&&(identical(other.label, _this.label) || other.label == _this.label)&&(identical(other.provider, _this.provider) || other.provider == _this.provider)&&(identical(other.origin, _this.origin) || other.origin == _this.origin)&&(identical(other.destination, _this.destination) || other.destination == _this.destination)&&(identical(other.distanceMeters, _this.distanceMeters) || other.distanceMeters == _this.distanceMeters)&&(identical(other.durationSeconds, _this.durationSeconds) || other.durationSeconds == _this.durationSeconds)&&(identical(other.computedAt, _this.computedAt) || other.computedAt == _this.computedAt)&&(identical(other.cached, _this.cached) || other.cached == _this.cached)&&const DeepCollectionEquality().equals(other.points, _this.points)&&(identical(other.geometry, _this.geometry) || other.geometry == _this.geometry));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as ApiRoute;
  return Object.hash(runtimeType,_this.orderId,_this.status,_this.leg,_this.label,_this.provider,_this.origin,_this.destination,_this.distanceMeters,_this.durationSeconds,_this.computedAt,_this.cached,const DeepCollectionEquality().hash(_this.points),_this.geometry);
}

@override
String toString() {
  final _this = this as ApiRoute;
  return 'ApiRoute(orderId: ${_this.orderId}, status: ${_this.status}, leg: ${_this.leg}, label: ${_this.label}, provider: ${_this.provider}, origin: ${_this.origin}, destination: ${_this.destination}, distanceMeters: ${_this.distanceMeters}, durationSeconds: ${_this.durationSeconds}, computedAt: ${_this.computedAt}, cached: ${_this.cached}, points: ${_this.points}, geometry: ${_this.geometry})';
}


}

/// @nodoc
abstract mixin class $ApiRouteCopyWith<$Res>  {
  factory $ApiRouteCopyWith(ApiRoute value, $Res Function(ApiRoute) _then) = _$ApiRouteCopyWithImpl;
@useResult
$Res call({
 String orderId,@OrderStatusConverter() OrderStatus status,@RouteLegConverter() RouteLeg leg, String label,@RouteProviderConverter() RouteProvider provider, ApiRoutePoint origin, ApiRoutePoint destination, int distanceMeters, int durationSeconds, DateTime? computedAt, bool cached, List<ApiRoutePoint>? points, ApiRouteGeometry? geometry
});


$ApiRoutePointCopyWith<$Res> get origin;$ApiRoutePointCopyWith<$Res> get destination;$ApiRouteGeometryCopyWith<$Res>? get geometry;

}
/// @nodoc
class _$ApiRouteCopyWithImpl<$Res>
    implements $ApiRouteCopyWith<$Res> {
  _$ApiRouteCopyWithImpl(this._self, this._then);

  final ApiRoute _self;
  final $Res Function(ApiRoute) _then;

/// Create a copy of ApiRoute
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? orderId = null,Object? status = null,Object? leg = null,Object? label = null,Object? provider = null,Object? origin = null,Object? destination = null,Object? distanceMeters = null,Object? durationSeconds = null,Object? computedAt = freezed,Object? cached = null,Object? points = freezed,Object? geometry = freezed,}) {
  return _then(ApiRoute(
orderId: null == orderId ? _self.orderId : orderId // ignore: cast_nullable_to_non_nullable
as String,status: null == status ? _self.status : status // ignore: cast_nullable_to_non_nullable
as OrderStatus,leg: null == leg ? _self.leg : leg // ignore: cast_nullable_to_non_nullable
as RouteLeg,label: null == label ? _self.label : label // ignore: cast_nullable_to_non_nullable
as String,provider: null == provider ? _self.provider : provider // ignore: cast_nullable_to_non_nullable
as RouteProvider,origin: null == origin ? _self.origin : origin // ignore: cast_nullable_to_non_nullable
as ApiRoutePoint,destination: null == destination ? _self.destination : destination // ignore: cast_nullable_to_non_nullable
as ApiRoutePoint,distanceMeters: null == distanceMeters ? _self.distanceMeters : distanceMeters // ignore: cast_nullable_to_non_nullable
as int,durationSeconds: null == durationSeconds ? _self.durationSeconds : durationSeconds // ignore: cast_nullable_to_non_nullable
as int,computedAt: freezed == computedAt ? _self.computedAt : computedAt // ignore: cast_nullable_to_non_nullable
as DateTime?,cached: null == cached ? _self.cached : cached // ignore: cast_nullable_to_non_nullable
as bool,points: freezed == points ? _self.points : points // ignore: cast_nullable_to_non_nullable
as List<ApiRoutePoint>?,geometry: freezed == geometry ? _self.geometry : geometry // ignore: cast_nullable_to_non_nullable
as ApiRouteGeometry?,
  ));
}
/// Create a copy of ApiRoute
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$ApiRoutePointCopyWith<$Res> get origin {
  
  return $ApiRoutePointCopyWith<$Res>(_self.origin, (value) {
    return _then(_self.copyWith(origin: value));
  });
}/// Create a copy of ApiRoute
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$ApiRoutePointCopyWith<$Res> get destination {
  
  return $ApiRoutePointCopyWith<$Res>(_self.destination, (value) {
    return _then(_self.copyWith(destination: value));
  });
}/// Create a copy of ApiRoute
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$ApiRouteGeometryCopyWith<$Res>? get geometry {
    if (_self.geometry == null) {
    return null;
  }

  return $ApiRouteGeometryCopyWith<$Res>(_self.geometry!, (value) {
    return _then(_self.copyWith(geometry: value));
  });
}
}


/// Adds pattern-matching-related methods to [ApiRoute].
extension ApiRoutePatterns on ApiRoute {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _ApiRoute value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _ApiRoute() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _ApiRoute value)  $default,){
final _that = this;
switch (_that) {
case _ApiRoute():
return $default(_that);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _ApiRoute value)?  $default,){
final _that = this;
switch (_that) {
case _ApiRoute() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String orderId, @OrderStatusConverter()  OrderStatus status, @RouteLegConverter()  RouteLeg leg,  String label, @RouteProviderConverter()  RouteProvider provider,  ApiRoutePoint origin,  ApiRoutePoint destination,  int distanceMeters,  int durationSeconds,  DateTime? computedAt,  bool cached,  List<ApiRoutePoint>? points,  ApiRouteGeometry? geometry)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _ApiRoute() when $default != null:
return $default(_that.orderId,_that.status,_that.leg,_that.label,_that.provider,_that.origin,_that.destination,_that.distanceMeters,_that.durationSeconds,_that.computedAt,_that.cached,_that.points,_that.geometry);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String orderId, @OrderStatusConverter()  OrderStatus status, @RouteLegConverter()  RouteLeg leg,  String label, @RouteProviderConverter()  RouteProvider provider,  ApiRoutePoint origin,  ApiRoutePoint destination,  int distanceMeters,  int durationSeconds,  DateTime? computedAt,  bool cached,  List<ApiRoutePoint>? points,  ApiRouteGeometry? geometry)  $default,) {final _that = this;
switch (_that) {
case _ApiRoute():
return $default(_that.orderId,_that.status,_that.leg,_that.label,_that.provider,_that.origin,_that.destination,_that.distanceMeters,_that.durationSeconds,_that.computedAt,_that.cached,_that.points,_that.geometry);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String orderId, @OrderStatusConverter()  OrderStatus status, @RouteLegConverter()  RouteLeg leg,  String label, @RouteProviderConverter()  RouteProvider provider,  ApiRoutePoint origin,  ApiRoutePoint destination,  int distanceMeters,  int durationSeconds,  DateTime? computedAt,  bool cached,  List<ApiRoutePoint>? points,  ApiRouteGeometry? geometry)?  $default,) {final _that = this;
switch (_that) {
case _ApiRoute() when $default != null:
return $default(_that.orderId,_that.status,_that.leg,_that.label,_that.provider,_that.origin,_that.destination,_that.distanceMeters,_that.durationSeconds,_that.computedAt,_that.cached,_that.points,_that.geometry);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _ApiRoute implements ApiRoute {
  const _ApiRoute({required this.orderId, @OrderStatusConverter() required this.status, @RouteLegConverter() required this.leg, this.label = '', @RouteProviderConverter() this.provider = RouteProvider.fallback, required this.origin, required this.destination, this.distanceMeters = 0, this.durationSeconds = 0, this.computedAt, this.cached = false,  List<ApiRoutePoint>? points, this.geometry}): _points = points;
  factory _ApiRoute.fromJson(Map<String, dynamic> json) => _$ApiRouteFromJson(json);

@override final  String orderId;
@override@OrderStatusConverter() final  OrderStatus status;
@override@RouteLegConverter() final  RouteLeg leg;
@override@JsonKey() final  String label;
@override@JsonKey()@RouteProviderConverter() final  RouteProvider provider;
@override final  ApiRoutePoint origin;
@override final  ApiRoutePoint destination;
@override@JsonKey() final  int distanceMeters;
@override@JsonKey() final  int durationSeconds;
@override final  DateTime? computedAt;
@override@JsonKey() final  bool cached;
 final  List<ApiRoutePoint>? _points;
@override List<ApiRoutePoint>? get points {
  final value = _points;
  if (value == null) return null;
  if (_points is EqualUnmodifiableListView) return _points;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(value);
}

@override final  ApiRouteGeometry? geometry;

/// Create a copy of ApiRoute
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$ApiRouteCopyWith<_ApiRoute> get copyWith => __$ApiRouteCopyWithImpl<_ApiRoute>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$ApiRouteToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _ApiRoute&&(identical(other.orderId, orderId) || other.orderId == orderId)&&(identical(other.status, status) || other.status == status)&&(identical(other.leg, leg) || other.leg == leg)&&(identical(other.label, label) || other.label == label)&&(identical(other.provider, provider) || other.provider == provider)&&(identical(other.origin, origin) || other.origin == origin)&&(identical(other.destination, destination) || other.destination == destination)&&(identical(other.distanceMeters, distanceMeters) || other.distanceMeters == distanceMeters)&&(identical(other.durationSeconds, durationSeconds) || other.durationSeconds == durationSeconds)&&(identical(other.computedAt, computedAt) || other.computedAt == computedAt)&&(identical(other.cached, cached) || other.cached == cached)&&const DeepCollectionEquality().equals(other.points, _points)&&(identical(other.geometry, geometry) || other.geometry == geometry));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,orderId,status,leg,label,provider,origin,destination,distanceMeters,durationSeconds,computedAt,cached,const DeepCollectionEquality().hash(_points),geometry);
}

@override
String toString() {
    return 'ApiRoute(orderId: $orderId, status: $status, leg: $leg, label: $label, provider: $provider, origin: $origin, destination: $destination, distanceMeters: $distanceMeters, durationSeconds: $durationSeconds, computedAt: $computedAt, cached: $cached, points: $points, geometry: $geometry)';
}


}

/// @nodoc
abstract mixin class _$ApiRouteCopyWith<$Res> implements $ApiRouteCopyWith<$Res> {
  factory _$ApiRouteCopyWith(_ApiRoute value, $Res Function(_ApiRoute) _then) = __$ApiRouteCopyWithImpl;
@override @useResult
$Res call({
 String orderId,@OrderStatusConverter() OrderStatus status,@RouteLegConverter() RouteLeg leg, String label,@RouteProviderConverter() RouteProvider provider, ApiRoutePoint origin, ApiRoutePoint destination, int distanceMeters, int durationSeconds, DateTime? computedAt, bool cached, List<ApiRoutePoint>? points, ApiRouteGeometry? geometry
});


@override $ApiRoutePointCopyWith<$Res> get origin;@override $ApiRoutePointCopyWith<$Res> get destination;@override $ApiRouteGeometryCopyWith<$Res>? get geometry;

}
/// @nodoc
class __$ApiRouteCopyWithImpl<$Res>
    implements _$ApiRouteCopyWith<$Res> {
  __$ApiRouteCopyWithImpl(this._self, this._then);

  final _ApiRoute _self;
  final $Res Function(_ApiRoute) _then;

/// Create a copy of ApiRoute
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? orderId = null,Object? status = null,Object? leg = null,Object? label = null,Object? provider = null,Object? origin = null,Object? destination = null,Object? distanceMeters = null,Object? durationSeconds = null,Object? computedAt = freezed,Object? cached = null,Object? points = freezed,Object? geometry = freezed,}) {
  return _then(_ApiRoute(
orderId: null == orderId ? _self.orderId : orderId // ignore: cast_nullable_to_non_nullable
as String,status: null == status ? _self.status : status // ignore: cast_nullable_to_non_nullable
as OrderStatus,leg: null == leg ? _self.leg : leg // ignore: cast_nullable_to_non_nullable
as RouteLeg,label: null == label ? _self.label : label // ignore: cast_nullable_to_non_nullable
as String,provider: null == provider ? _self.provider : provider // ignore: cast_nullable_to_non_nullable
as RouteProvider,origin: null == origin ? _self.origin : origin // ignore: cast_nullable_to_non_nullable
as ApiRoutePoint,destination: null == destination ? _self.destination : destination // ignore: cast_nullable_to_non_nullable
as ApiRoutePoint,distanceMeters: null == distanceMeters ? _self.distanceMeters : distanceMeters // ignore: cast_nullable_to_non_nullable
as int,durationSeconds: null == durationSeconds ? _self.durationSeconds : durationSeconds // ignore: cast_nullable_to_non_nullable
as int,computedAt: freezed == computedAt ? _self.computedAt : computedAt // ignore: cast_nullable_to_non_nullable
as DateTime?,cached: null == cached ? _self.cached : cached // ignore: cast_nullable_to_non_nullable
as bool,points: freezed == points ? _self._points : points // ignore: cast_nullable_to_non_nullable
as List<ApiRoutePoint>?,geometry: freezed == geometry ? _self.geometry : geometry // ignore: cast_nullable_to_non_nullable
as ApiRouteGeometry?,
  ));
}

/// Create a copy of ApiRoute
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$ApiRoutePointCopyWith<$Res> get origin {
  
  return $ApiRoutePointCopyWith<$Res>(_self.origin, (value) {
    return _then(_self.copyWith(origin: value));
  });
}/// Create a copy of ApiRoute
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$ApiRoutePointCopyWith<$Res> get destination {
  
  return $ApiRoutePointCopyWith<$Res>(_self.destination, (value) {
    return _then(_self.copyWith(destination: value));
  });
}/// Create a copy of ApiRoute
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$ApiRouteGeometryCopyWith<$Res>? get geometry {
    if (_self.geometry == null) {
    return null;
  }

  return $ApiRouteGeometryCopyWith<$Res>(_self.geometry!, (value) {
    return _then(_self.copyWith(geometry: value));
  });
}
}


/// @nodoc
mixin _$ApiRouteProgress {

 int get index; ApiRoutePoint get snapped; int get traveledMeters; int get remainingMeters; double get ratio; double get bearingDegrees; int get etaSeconds;
/// Create a copy of ApiRouteProgress
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ApiRouteProgressCopyWith<ApiRouteProgress> get copyWith => _$ApiRouteProgressCopyWithImpl<ApiRouteProgress>(this as ApiRouteProgress, _$identity);

  /// Serializes this ApiRouteProgress to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as ApiRouteProgress;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is ApiRouteProgress&&(identical(other.index, _this.index) || other.index == _this.index)&&(identical(other.snapped, _this.snapped) || other.snapped == _this.snapped)&&(identical(other.traveledMeters, _this.traveledMeters) || other.traveledMeters == _this.traveledMeters)&&(identical(other.remainingMeters, _this.remainingMeters) || other.remainingMeters == _this.remainingMeters)&&(identical(other.ratio, _this.ratio) || other.ratio == _this.ratio)&&(identical(other.bearingDegrees, _this.bearingDegrees) || other.bearingDegrees == _this.bearingDegrees)&&(identical(other.etaSeconds, _this.etaSeconds) || other.etaSeconds == _this.etaSeconds));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as ApiRouteProgress;
  return Object.hash(runtimeType,_this.index,_this.snapped,_this.traveledMeters,_this.remainingMeters,_this.ratio,_this.bearingDegrees,_this.etaSeconds);
}

@override
String toString() {
  final _this = this as ApiRouteProgress;
  return 'ApiRouteProgress(index: ${_this.index}, snapped: ${_this.snapped}, traveledMeters: ${_this.traveledMeters}, remainingMeters: ${_this.remainingMeters}, ratio: ${_this.ratio}, bearingDegrees: ${_this.bearingDegrees}, etaSeconds: ${_this.etaSeconds})';
}


}

/// @nodoc
abstract mixin class $ApiRouteProgressCopyWith<$Res>  {
  factory $ApiRouteProgressCopyWith(ApiRouteProgress value, $Res Function(ApiRouteProgress) _then) = _$ApiRouteProgressCopyWithImpl;
@useResult
$Res call({
 int index, ApiRoutePoint snapped, int traveledMeters, int remainingMeters, double ratio, double bearingDegrees, int etaSeconds
});


$ApiRoutePointCopyWith<$Res> get snapped;

}
/// @nodoc
class _$ApiRouteProgressCopyWithImpl<$Res>
    implements $ApiRouteProgressCopyWith<$Res> {
  _$ApiRouteProgressCopyWithImpl(this._self, this._then);

  final ApiRouteProgress _self;
  final $Res Function(ApiRouteProgress) _then;

/// Create a copy of ApiRouteProgress
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? index = null,Object? snapped = null,Object? traveledMeters = null,Object? remainingMeters = null,Object? ratio = null,Object? bearingDegrees = null,Object? etaSeconds = null,}) {
  return _then(ApiRouteProgress(
index: null == index ? _self.index : index // ignore: cast_nullable_to_non_nullable
as int,snapped: null == snapped ? _self.snapped : snapped // ignore: cast_nullable_to_non_nullable
as ApiRoutePoint,traveledMeters: null == traveledMeters ? _self.traveledMeters : traveledMeters // ignore: cast_nullable_to_non_nullable
as int,remainingMeters: null == remainingMeters ? _self.remainingMeters : remainingMeters // ignore: cast_nullable_to_non_nullable
as int,ratio: null == ratio ? _self.ratio : ratio // ignore: cast_nullable_to_non_nullable
as double,bearingDegrees: null == bearingDegrees ? _self.bearingDegrees : bearingDegrees // ignore: cast_nullable_to_non_nullable
as double,etaSeconds: null == etaSeconds ? _self.etaSeconds : etaSeconds // ignore: cast_nullable_to_non_nullable
as int,
  ));
}
/// Create a copy of ApiRouteProgress
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$ApiRoutePointCopyWith<$Res> get snapped {
  
  return $ApiRoutePointCopyWith<$Res>(_self.snapped, (value) {
    return _then(_self.copyWith(snapped: value));
  });
}
}


/// Adds pattern-matching-related methods to [ApiRouteProgress].
extension ApiRouteProgressPatterns on ApiRouteProgress {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _ApiRouteProgress value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _ApiRouteProgress() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _ApiRouteProgress value)  $default,){
final _that = this;
switch (_that) {
case _ApiRouteProgress():
return $default(_that);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _ApiRouteProgress value)?  $default,){
final _that = this;
switch (_that) {
case _ApiRouteProgress() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( int index,  ApiRoutePoint snapped,  int traveledMeters,  int remainingMeters,  double ratio,  double bearingDegrees,  int etaSeconds)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _ApiRouteProgress() when $default != null:
return $default(_that.index,_that.snapped,_that.traveledMeters,_that.remainingMeters,_that.ratio,_that.bearingDegrees,_that.etaSeconds);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( int index,  ApiRoutePoint snapped,  int traveledMeters,  int remainingMeters,  double ratio,  double bearingDegrees,  int etaSeconds)  $default,) {final _that = this;
switch (_that) {
case _ApiRouteProgress():
return $default(_that.index,_that.snapped,_that.traveledMeters,_that.remainingMeters,_that.ratio,_that.bearingDegrees,_that.etaSeconds);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( int index,  ApiRoutePoint snapped,  int traveledMeters,  int remainingMeters,  double ratio,  double bearingDegrees,  int etaSeconds)?  $default,) {final _that = this;
switch (_that) {
case _ApiRouteProgress() when $default != null:
return $default(_that.index,_that.snapped,_that.traveledMeters,_that.remainingMeters,_that.ratio,_that.bearingDegrees,_that.etaSeconds);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _ApiRouteProgress implements ApiRouteProgress {
  const _ApiRouteProgress({this.index = 0, required this.snapped, this.traveledMeters = 0, this.remainingMeters = 0, this.ratio = 0, this.bearingDegrees = 0, this.etaSeconds = 0});
  factory _ApiRouteProgress.fromJson(Map<String, dynamic> json) => _$ApiRouteProgressFromJson(json);

@override@JsonKey() final  int index;
@override final  ApiRoutePoint snapped;
@override@JsonKey() final  int traveledMeters;
@override@JsonKey() final  int remainingMeters;
@override@JsonKey() final  double ratio;
@override@JsonKey() final  double bearingDegrees;
@override@JsonKey() final  int etaSeconds;

/// Create a copy of ApiRouteProgress
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$ApiRouteProgressCopyWith<_ApiRouteProgress> get copyWith => __$ApiRouteProgressCopyWithImpl<_ApiRouteProgress>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$ApiRouteProgressToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _ApiRouteProgress&&(identical(other.index, index) || other.index == index)&&(identical(other.snapped, snapped) || other.snapped == snapped)&&(identical(other.traveledMeters, traveledMeters) || other.traveledMeters == traveledMeters)&&(identical(other.remainingMeters, remainingMeters) || other.remainingMeters == remainingMeters)&&(identical(other.ratio, ratio) || other.ratio == ratio)&&(identical(other.bearingDegrees, bearingDegrees) || other.bearingDegrees == bearingDegrees)&&(identical(other.etaSeconds, etaSeconds) || other.etaSeconds == etaSeconds));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,index,snapped,traveledMeters,remainingMeters,ratio,bearingDegrees,etaSeconds);
}

@override
String toString() {
    return 'ApiRouteProgress(index: $index, snapped: $snapped, traveledMeters: $traveledMeters, remainingMeters: $remainingMeters, ratio: $ratio, bearingDegrees: $bearingDegrees, etaSeconds: $etaSeconds)';
}


}

/// @nodoc
abstract mixin class _$ApiRouteProgressCopyWith<$Res> implements $ApiRouteProgressCopyWith<$Res> {
  factory _$ApiRouteProgressCopyWith(_ApiRouteProgress value, $Res Function(_ApiRouteProgress) _then) = __$ApiRouteProgressCopyWithImpl;
@override @useResult
$Res call({
 int index, ApiRoutePoint snapped, int traveledMeters, int remainingMeters, double ratio, double bearingDegrees, int etaSeconds
});


@override $ApiRoutePointCopyWith<$Res> get snapped;

}
/// @nodoc
class __$ApiRouteProgressCopyWithImpl<$Res>
    implements _$ApiRouteProgressCopyWith<$Res> {
  __$ApiRouteProgressCopyWithImpl(this._self, this._then);

  final _ApiRouteProgress _self;
  final $Res Function(_ApiRouteProgress) _then;

/// Create a copy of ApiRouteProgress
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? index = null,Object? snapped = null,Object? traveledMeters = null,Object? remainingMeters = null,Object? ratio = null,Object? bearingDegrees = null,Object? etaSeconds = null,}) {
  return _then(_ApiRouteProgress(
index: null == index ? _self.index : index // ignore: cast_nullable_to_non_nullable
as int,snapped: null == snapped ? _self.snapped : snapped // ignore: cast_nullable_to_non_nullable
as ApiRoutePoint,traveledMeters: null == traveledMeters ? _self.traveledMeters : traveledMeters // ignore: cast_nullable_to_non_nullable
as int,remainingMeters: null == remainingMeters ? _self.remainingMeters : remainingMeters // ignore: cast_nullable_to_non_nullable
as int,ratio: null == ratio ? _self.ratio : ratio // ignore: cast_nullable_to_non_nullable
as double,bearingDegrees: null == bearingDegrees ? _self.bearingDegrees : bearingDegrees // ignore: cast_nullable_to_non_nullable
as double,etaSeconds: null == etaSeconds ? _self.etaSeconds : etaSeconds // ignore: cast_nullable_to_non_nullable
as int,
  ));
}

/// Create a copy of ApiRouteProgress
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$ApiRoutePointCopyWith<$Res> get snapped {
  
  return $ApiRoutePointCopyWith<$Res>(_self.snapped, (value) {
    return _then(_self.copyWith(snapped: value));
  });
}
}


/// @nodoc
mixin _$ApiDriverLocation {

 double get lat; double get lng; DateTime? get updatedAt;
/// Create a copy of ApiDriverLocation
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ApiDriverLocationCopyWith<ApiDriverLocation> get copyWith => _$ApiDriverLocationCopyWithImpl<ApiDriverLocation>(this as ApiDriverLocation, _$identity);

  /// Serializes this ApiDriverLocation to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as ApiDriverLocation;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is ApiDriverLocation&&(identical(other.lat, _this.lat) || other.lat == _this.lat)&&(identical(other.lng, _this.lng) || other.lng == _this.lng)&&(identical(other.updatedAt, _this.updatedAt) || other.updatedAt == _this.updatedAt));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as ApiDriverLocation;
  return Object.hash(runtimeType,_this.lat,_this.lng,_this.updatedAt);
}

@override
String toString() {
  final _this = this as ApiDriverLocation;
  return 'ApiDriverLocation(lat: ${_this.lat}, lng: ${_this.lng}, updatedAt: ${_this.updatedAt})';
}


}

/// @nodoc
abstract mixin class $ApiDriverLocationCopyWith<$Res>  {
  factory $ApiDriverLocationCopyWith(ApiDriverLocation value, $Res Function(ApiDriverLocation) _then) = _$ApiDriverLocationCopyWithImpl;
@useResult
$Res call({
 double lat, double lng, DateTime? updatedAt
});




}
/// @nodoc
class _$ApiDriverLocationCopyWithImpl<$Res>
    implements $ApiDriverLocationCopyWith<$Res> {
  _$ApiDriverLocationCopyWithImpl(this._self, this._then);

  final ApiDriverLocation _self;
  final $Res Function(ApiDriverLocation) _then;

/// Create a copy of ApiDriverLocation
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? lat = null,Object? lng = null,Object? updatedAt = freezed,}) {
  return _then(ApiDriverLocation(
lat: null == lat ? _self.lat : lat // ignore: cast_nullable_to_non_nullable
as double,lng: null == lng ? _self.lng : lng // ignore: cast_nullable_to_non_nullable
as double,updatedAt: freezed == updatedAt ? _self.updatedAt : updatedAt // ignore: cast_nullable_to_non_nullable
as DateTime?,
  ));
}

}


/// Adds pattern-matching-related methods to [ApiDriverLocation].
extension ApiDriverLocationPatterns on ApiDriverLocation {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _ApiDriverLocation value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _ApiDriverLocation() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _ApiDriverLocation value)  $default,){
final _that = this;
switch (_that) {
case _ApiDriverLocation():
return $default(_that);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _ApiDriverLocation value)?  $default,){
final _that = this;
switch (_that) {
case _ApiDriverLocation() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( double lat,  double lng,  DateTime? updatedAt)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _ApiDriverLocation() when $default != null:
return $default(_that.lat,_that.lng,_that.updatedAt);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( double lat,  double lng,  DateTime? updatedAt)  $default,) {final _that = this;
switch (_that) {
case _ApiDriverLocation():
return $default(_that.lat,_that.lng,_that.updatedAt);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( double lat,  double lng,  DateTime? updatedAt)?  $default,) {final _that = this;
switch (_that) {
case _ApiDriverLocation() when $default != null:
return $default(_that.lat,_that.lng,_that.updatedAt);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _ApiDriverLocation implements ApiDriverLocation {
  const _ApiDriverLocation({required this.lat, required this.lng, this.updatedAt});
  factory _ApiDriverLocation.fromJson(Map<String, dynamic> json) => _$ApiDriverLocationFromJson(json);

@override final  double lat;
@override final  double lng;
@override final  DateTime? updatedAt;

/// Create a copy of ApiDriverLocation
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$ApiDriverLocationCopyWith<_ApiDriverLocation> get copyWith => __$ApiDriverLocationCopyWithImpl<_ApiDriverLocation>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$ApiDriverLocationToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _ApiDriverLocation&&(identical(other.lat, lat) || other.lat == lat)&&(identical(other.lng, lng) || other.lng == lng)&&(identical(other.updatedAt, updatedAt) || other.updatedAt == updatedAt));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,lat,lng,updatedAt);
}

@override
String toString() {
    return 'ApiDriverLocation(lat: $lat, lng: $lng, updatedAt: $updatedAt)';
}


}

/// @nodoc
abstract mixin class _$ApiDriverLocationCopyWith<$Res> implements $ApiDriverLocationCopyWith<$Res> {
  factory _$ApiDriverLocationCopyWith(_ApiDriverLocation value, $Res Function(_ApiDriverLocation) _then) = __$ApiDriverLocationCopyWithImpl;
@override @useResult
$Res call({
 double lat, double lng, DateTime? updatedAt
});




}
/// @nodoc
class __$ApiDriverLocationCopyWithImpl<$Res>
    implements _$ApiDriverLocationCopyWith<$Res> {
  __$ApiDriverLocationCopyWithImpl(this._self, this._then);

  final _ApiDriverLocation _self;
  final $Res Function(_ApiDriverLocation) _then;

/// Create a copy of ApiDriverLocation
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? lat = null,Object? lng = null,Object? updatedAt = freezed,}) {
  return _then(_ApiDriverLocation(
lat: null == lat ? _self.lat : lat // ignore: cast_nullable_to_non_nullable
as double,lng: null == lng ? _self.lng : lng // ignore: cast_nullable_to_non_nullable
as double,updatedAt: freezed == updatedAt ? _self.updatedAt : updatedAt // ignore: cast_nullable_to_non_nullable
as DateTime?,
  ));
}


}


/// @nodoc
mixin _$ApiChannelInfo {

 String get path; String get ticketPath; String get ticketQueryParam; String get ticketHeader; int get protocolVersion; int get heartbeatSeconds;
/// Create a copy of ApiChannelInfo
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ApiChannelInfoCopyWith<ApiChannelInfo> get copyWith => _$ApiChannelInfoCopyWithImpl<ApiChannelInfo>(this as ApiChannelInfo, _$identity);

  /// Serializes this ApiChannelInfo to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as ApiChannelInfo;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is ApiChannelInfo&&(identical(other.path, _this.path) || other.path == _this.path)&&(identical(other.ticketPath, _this.ticketPath) || other.ticketPath == _this.ticketPath)&&(identical(other.ticketQueryParam, _this.ticketQueryParam) || other.ticketQueryParam == _this.ticketQueryParam)&&(identical(other.ticketHeader, _this.ticketHeader) || other.ticketHeader == _this.ticketHeader)&&(identical(other.protocolVersion, _this.protocolVersion) || other.protocolVersion == _this.protocolVersion)&&(identical(other.heartbeatSeconds, _this.heartbeatSeconds) || other.heartbeatSeconds == _this.heartbeatSeconds));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as ApiChannelInfo;
  return Object.hash(runtimeType,_this.path,_this.ticketPath,_this.ticketQueryParam,_this.ticketHeader,_this.protocolVersion,_this.heartbeatSeconds);
}

@override
String toString() {
  final _this = this as ApiChannelInfo;
  return 'ApiChannelInfo(path: ${_this.path}, ticketPath: ${_this.ticketPath}, ticketQueryParam: ${_this.ticketQueryParam}, ticketHeader: ${_this.ticketHeader}, protocolVersion: ${_this.protocolVersion}, heartbeatSeconds: ${_this.heartbeatSeconds})';
}


}

/// @nodoc
abstract mixin class $ApiChannelInfoCopyWith<$Res>  {
  factory $ApiChannelInfoCopyWith(ApiChannelInfo value, $Res Function(ApiChannelInfo) _then) = _$ApiChannelInfoCopyWithImpl;
@useResult
$Res call({
 String path, String ticketPath, String ticketQueryParam, String ticketHeader, int protocolVersion, int heartbeatSeconds
});




}
/// @nodoc
class _$ApiChannelInfoCopyWithImpl<$Res>
    implements $ApiChannelInfoCopyWith<$Res> {
  _$ApiChannelInfoCopyWithImpl(this._self, this._then);

  final ApiChannelInfo _self;
  final $Res Function(ApiChannelInfo) _then;

/// Create a copy of ApiChannelInfo
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? path = null,Object? ticketPath = null,Object? ticketQueryParam = null,Object? ticketHeader = null,Object? protocolVersion = null,Object? heartbeatSeconds = null,}) {
  return _then(ApiChannelInfo(
path: null == path ? _self.path : path // ignore: cast_nullable_to_non_nullable
as String,ticketPath: null == ticketPath ? _self.ticketPath : ticketPath // ignore: cast_nullable_to_non_nullable
as String,ticketQueryParam: null == ticketQueryParam ? _self.ticketQueryParam : ticketQueryParam // ignore: cast_nullable_to_non_nullable
as String,ticketHeader: null == ticketHeader ? _self.ticketHeader : ticketHeader // ignore: cast_nullable_to_non_nullable
as String,protocolVersion: null == protocolVersion ? _self.protocolVersion : protocolVersion // ignore: cast_nullable_to_non_nullable
as int,heartbeatSeconds: null == heartbeatSeconds ? _self.heartbeatSeconds : heartbeatSeconds // ignore: cast_nullable_to_non_nullable
as int,
  ));
}

}


/// Adds pattern-matching-related methods to [ApiChannelInfo].
extension ApiChannelInfoPatterns on ApiChannelInfo {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _ApiChannelInfo value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _ApiChannelInfo() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _ApiChannelInfo value)  $default,){
final _that = this;
switch (_that) {
case _ApiChannelInfo():
return $default(_that);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _ApiChannelInfo value)?  $default,){
final _that = this;
switch (_that) {
case _ApiChannelInfo() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String path,  String ticketPath,  String ticketQueryParam,  String ticketHeader,  int protocolVersion,  int heartbeatSeconds)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _ApiChannelInfo() when $default != null:
return $default(_that.path,_that.ticketPath,_that.ticketQueryParam,_that.ticketHeader,_that.protocolVersion,_that.heartbeatSeconds);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String path,  String ticketPath,  String ticketQueryParam,  String ticketHeader,  int protocolVersion,  int heartbeatSeconds)  $default,) {final _that = this;
switch (_that) {
case _ApiChannelInfo():
return $default(_that.path,_that.ticketPath,_that.ticketQueryParam,_that.ticketHeader,_that.protocolVersion,_that.heartbeatSeconds);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String path,  String ticketPath,  String ticketQueryParam,  String ticketHeader,  int protocolVersion,  int heartbeatSeconds)?  $default,) {final _that = this;
switch (_that) {
case _ApiChannelInfo() when $default != null:
return $default(_that.path,_that.ticketPath,_that.ticketQueryParam,_that.ticketHeader,_that.protocolVersion,_that.heartbeatSeconds);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _ApiChannelInfo implements ApiChannelInfo {
  const _ApiChannelInfo({this.path = '', this.ticketPath = '', this.ticketQueryParam = 'ticket', this.ticketHeader = 'x-channel-ticket', this.protocolVersion = 1, this.heartbeatSeconds = 30});
  factory _ApiChannelInfo.fromJson(Map<String, dynamic> json) => _$ApiChannelInfoFromJson(json);

@override@JsonKey() final  String path;
@override@JsonKey() final  String ticketPath;
@override@JsonKey() final  String ticketQueryParam;
@override@JsonKey() final  String ticketHeader;
@override@JsonKey() final  int protocolVersion;
@override@JsonKey() final  int heartbeatSeconds;

/// Create a copy of ApiChannelInfo
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$ApiChannelInfoCopyWith<_ApiChannelInfo> get copyWith => __$ApiChannelInfoCopyWithImpl<_ApiChannelInfo>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$ApiChannelInfoToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _ApiChannelInfo&&(identical(other.path, path) || other.path == path)&&(identical(other.ticketPath, ticketPath) || other.ticketPath == ticketPath)&&(identical(other.ticketQueryParam, ticketQueryParam) || other.ticketQueryParam == ticketQueryParam)&&(identical(other.ticketHeader, ticketHeader) || other.ticketHeader == ticketHeader)&&(identical(other.protocolVersion, protocolVersion) || other.protocolVersion == protocolVersion)&&(identical(other.heartbeatSeconds, heartbeatSeconds) || other.heartbeatSeconds == heartbeatSeconds));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,path,ticketPath,ticketQueryParam,ticketHeader,protocolVersion,heartbeatSeconds);
}

@override
String toString() {
    return 'ApiChannelInfo(path: $path, ticketPath: $ticketPath, ticketQueryParam: $ticketQueryParam, ticketHeader: $ticketHeader, protocolVersion: $protocolVersion, heartbeatSeconds: $heartbeatSeconds)';
}


}

/// @nodoc
abstract mixin class _$ApiChannelInfoCopyWith<$Res> implements $ApiChannelInfoCopyWith<$Res> {
  factory _$ApiChannelInfoCopyWith(_ApiChannelInfo value, $Res Function(_ApiChannelInfo) _then) = __$ApiChannelInfoCopyWithImpl;
@override @useResult
$Res call({
 String path, String ticketPath, String ticketQueryParam, String ticketHeader, int protocolVersion, int heartbeatSeconds
});




}
/// @nodoc
class __$ApiChannelInfoCopyWithImpl<$Res>
    implements _$ApiChannelInfoCopyWith<$Res> {
  __$ApiChannelInfoCopyWithImpl(this._self, this._then);

  final _ApiChannelInfo _self;
  final $Res Function(_ApiChannelInfo) _then;

/// Create a copy of ApiChannelInfo
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? path = null,Object? ticketPath = null,Object? ticketQueryParam = null,Object? ticketHeader = null,Object? protocolVersion = null,Object? heartbeatSeconds = null,}) {
  return _then(_ApiChannelInfo(
path: null == path ? _self.path : path // ignore: cast_nullable_to_non_nullable
as String,ticketPath: null == ticketPath ? _self.ticketPath : ticketPath // ignore: cast_nullable_to_non_nullable
as String,ticketQueryParam: null == ticketQueryParam ? _self.ticketQueryParam : ticketQueryParam // ignore: cast_nullable_to_non_nullable
as String,ticketHeader: null == ticketHeader ? _self.ticketHeader : ticketHeader // ignore: cast_nullable_to_non_nullable
as String,protocolVersion: null == protocolVersion ? _self.protocolVersion : protocolVersion // ignore: cast_nullable_to_non_nullable
as int,heartbeatSeconds: null == heartbeatSeconds ? _self.heartbeatSeconds : heartbeatSeconds // ignore: cast_nullable_to_non_nullable
as int,
  ));
}


}


/// @nodoc
mixin _$ApiChannelTicket {

 String get url; String get ticket; String get ticketHeader; String get ticketQueryParam; int get expiresInSeconds; int get heartbeatSeconds; int get protocolVersion;
/// Create a copy of ApiChannelTicket
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ApiChannelTicketCopyWith<ApiChannelTicket> get copyWith => _$ApiChannelTicketCopyWithImpl<ApiChannelTicket>(this as ApiChannelTicket, _$identity);

  /// Serializes this ApiChannelTicket to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as ApiChannelTicket;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is ApiChannelTicket&&(identical(other.url, _this.url) || other.url == _this.url)&&(identical(other.ticket, _this.ticket) || other.ticket == _this.ticket)&&(identical(other.ticketHeader, _this.ticketHeader) || other.ticketHeader == _this.ticketHeader)&&(identical(other.ticketQueryParam, _this.ticketQueryParam) || other.ticketQueryParam == _this.ticketQueryParam)&&(identical(other.expiresInSeconds, _this.expiresInSeconds) || other.expiresInSeconds == _this.expiresInSeconds)&&(identical(other.heartbeatSeconds, _this.heartbeatSeconds) || other.heartbeatSeconds == _this.heartbeatSeconds)&&(identical(other.protocolVersion, _this.protocolVersion) || other.protocolVersion == _this.protocolVersion));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as ApiChannelTicket;
  return Object.hash(runtimeType,_this.url,_this.ticket,_this.ticketHeader,_this.ticketQueryParam,_this.expiresInSeconds,_this.heartbeatSeconds,_this.protocolVersion);
}

@override
String toString() {
  final _this = this as ApiChannelTicket;
  return 'ApiChannelTicket(url: ${_this.url}, ticket: ${_this.ticket}, ticketHeader: ${_this.ticketHeader}, ticketQueryParam: ${_this.ticketQueryParam}, expiresInSeconds: ${_this.expiresInSeconds}, heartbeatSeconds: ${_this.heartbeatSeconds}, protocolVersion: ${_this.protocolVersion})';
}


}

/// @nodoc
abstract mixin class $ApiChannelTicketCopyWith<$Res>  {
  factory $ApiChannelTicketCopyWith(ApiChannelTicket value, $Res Function(ApiChannelTicket) _then) = _$ApiChannelTicketCopyWithImpl;
@useResult
$Res call({
 String url, String ticket, String ticketHeader, String ticketQueryParam, int expiresInSeconds, int heartbeatSeconds, int protocolVersion
});




}
/// @nodoc
class _$ApiChannelTicketCopyWithImpl<$Res>
    implements $ApiChannelTicketCopyWith<$Res> {
  _$ApiChannelTicketCopyWithImpl(this._self, this._then);

  final ApiChannelTicket _self;
  final $Res Function(ApiChannelTicket) _then;

/// Create a copy of ApiChannelTicket
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? url = null,Object? ticket = null,Object? ticketHeader = null,Object? ticketQueryParam = null,Object? expiresInSeconds = null,Object? heartbeatSeconds = null,Object? protocolVersion = null,}) {
  return _then(ApiChannelTicket(
url: null == url ? _self.url : url // ignore: cast_nullable_to_non_nullable
as String,ticket: null == ticket ? _self.ticket : ticket // ignore: cast_nullable_to_non_nullable
as String,ticketHeader: null == ticketHeader ? _self.ticketHeader : ticketHeader // ignore: cast_nullable_to_non_nullable
as String,ticketQueryParam: null == ticketQueryParam ? _self.ticketQueryParam : ticketQueryParam // ignore: cast_nullable_to_non_nullable
as String,expiresInSeconds: null == expiresInSeconds ? _self.expiresInSeconds : expiresInSeconds // ignore: cast_nullable_to_non_nullable
as int,heartbeatSeconds: null == heartbeatSeconds ? _self.heartbeatSeconds : heartbeatSeconds // ignore: cast_nullable_to_non_nullable
as int,protocolVersion: null == protocolVersion ? _self.protocolVersion : protocolVersion // ignore: cast_nullable_to_non_nullable
as int,
  ));
}

}


/// Adds pattern-matching-related methods to [ApiChannelTicket].
extension ApiChannelTicketPatterns on ApiChannelTicket {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _ApiChannelTicket value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _ApiChannelTicket() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _ApiChannelTicket value)  $default,){
final _that = this;
switch (_that) {
case _ApiChannelTicket():
return $default(_that);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _ApiChannelTicket value)?  $default,){
final _that = this;
switch (_that) {
case _ApiChannelTicket() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String url,  String ticket,  String ticketHeader,  String ticketQueryParam,  int expiresInSeconds,  int heartbeatSeconds,  int protocolVersion)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _ApiChannelTicket() when $default != null:
return $default(_that.url,_that.ticket,_that.ticketHeader,_that.ticketQueryParam,_that.expiresInSeconds,_that.heartbeatSeconds,_that.protocolVersion);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String url,  String ticket,  String ticketHeader,  String ticketQueryParam,  int expiresInSeconds,  int heartbeatSeconds,  int protocolVersion)  $default,) {final _that = this;
switch (_that) {
case _ApiChannelTicket():
return $default(_that.url,_that.ticket,_that.ticketHeader,_that.ticketQueryParam,_that.expiresInSeconds,_that.heartbeatSeconds,_that.protocolVersion);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String url,  String ticket,  String ticketHeader,  String ticketQueryParam,  int expiresInSeconds,  int heartbeatSeconds,  int protocolVersion)?  $default,) {final _that = this;
switch (_that) {
case _ApiChannelTicket() when $default != null:
return $default(_that.url,_that.ticket,_that.ticketHeader,_that.ticketQueryParam,_that.expiresInSeconds,_that.heartbeatSeconds,_that.protocolVersion);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _ApiChannelTicket implements ApiChannelTicket {
  const _ApiChannelTicket({required this.url, required this.ticket, this.ticketHeader = 'x-channel-ticket', this.ticketQueryParam = 'ticket', this.expiresInSeconds = 60, this.heartbeatSeconds = 30, this.protocolVersion = 1});
  factory _ApiChannelTicket.fromJson(Map<String, dynamic> json) => _$ApiChannelTicketFromJson(json);

@override final  String url;
@override final  String ticket;
@override@JsonKey() final  String ticketHeader;
@override@JsonKey() final  String ticketQueryParam;
@override@JsonKey() final  int expiresInSeconds;
@override@JsonKey() final  int heartbeatSeconds;
@override@JsonKey() final  int protocolVersion;

/// Create a copy of ApiChannelTicket
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$ApiChannelTicketCopyWith<_ApiChannelTicket> get copyWith => __$ApiChannelTicketCopyWithImpl<_ApiChannelTicket>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$ApiChannelTicketToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _ApiChannelTicket&&(identical(other.url, url) || other.url == url)&&(identical(other.ticket, ticket) || other.ticket == ticket)&&(identical(other.ticketHeader, ticketHeader) || other.ticketHeader == ticketHeader)&&(identical(other.ticketQueryParam, ticketQueryParam) || other.ticketQueryParam == ticketQueryParam)&&(identical(other.expiresInSeconds, expiresInSeconds) || other.expiresInSeconds == expiresInSeconds)&&(identical(other.heartbeatSeconds, heartbeatSeconds) || other.heartbeatSeconds == heartbeatSeconds)&&(identical(other.protocolVersion, protocolVersion) || other.protocolVersion == protocolVersion));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,url,ticket,ticketHeader,ticketQueryParam,expiresInSeconds,heartbeatSeconds,protocolVersion);
}

@override
String toString() {
    return 'ApiChannelTicket(url: $url, ticket: $ticket, ticketHeader: $ticketHeader, ticketQueryParam: $ticketQueryParam, expiresInSeconds: $expiresInSeconds, heartbeatSeconds: $heartbeatSeconds, protocolVersion: $protocolVersion)';
}


}

/// @nodoc
abstract mixin class _$ApiChannelTicketCopyWith<$Res> implements $ApiChannelTicketCopyWith<$Res> {
  factory _$ApiChannelTicketCopyWith(_ApiChannelTicket value, $Res Function(_ApiChannelTicket) _then) = __$ApiChannelTicketCopyWithImpl;
@override @useResult
$Res call({
 String url, String ticket, String ticketHeader, String ticketQueryParam, int expiresInSeconds, int heartbeatSeconds, int protocolVersion
});




}
/// @nodoc
class __$ApiChannelTicketCopyWithImpl<$Res>
    implements _$ApiChannelTicketCopyWith<$Res> {
  __$ApiChannelTicketCopyWithImpl(this._self, this._then);

  final _ApiChannelTicket _self;
  final $Res Function(_ApiChannelTicket) _then;

/// Create a copy of ApiChannelTicket
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? url = null,Object? ticket = null,Object? ticketHeader = null,Object? ticketQueryParam = null,Object? expiresInSeconds = null,Object? heartbeatSeconds = null,Object? protocolVersion = null,}) {
  return _then(_ApiChannelTicket(
url: null == url ? _self.url : url // ignore: cast_nullable_to_non_nullable
as String,ticket: null == ticket ? _self.ticket : ticket // ignore: cast_nullable_to_non_nullable
as String,ticketHeader: null == ticketHeader ? _self.ticketHeader : ticketHeader // ignore: cast_nullable_to_non_nullable
as String,ticketQueryParam: null == ticketQueryParam ? _self.ticketQueryParam : ticketQueryParam // ignore: cast_nullable_to_non_nullable
as String,expiresInSeconds: null == expiresInSeconds ? _self.expiresInSeconds : expiresInSeconds // ignore: cast_nullable_to_non_nullable
as int,heartbeatSeconds: null == heartbeatSeconds ? _self.heartbeatSeconds : heartbeatSeconds // ignore: cast_nullable_to_non_nullable
as int,protocolVersion: null == protocolVersion ? _self.protocolVersion : protocolVersion // ignore: cast_nullable_to_non_nullable
as int,
  ));
}


}


/// @nodoc
mixin _$ApiChatImage {

 String get url; String get mime; int get width; int get height; int get bytes;
/// Create a copy of ApiChatImage
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ApiChatImageCopyWith<ApiChatImage> get copyWith => _$ApiChatImageCopyWithImpl<ApiChatImage>(this as ApiChatImage, _$identity);

  /// Serializes this ApiChatImage to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as ApiChatImage;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is ApiChatImage&&(identical(other.url, _this.url) || other.url == _this.url)&&(identical(other.mime, _this.mime) || other.mime == _this.mime)&&(identical(other.width, _this.width) || other.width == _this.width)&&(identical(other.height, _this.height) || other.height == _this.height)&&(identical(other.bytes, _this.bytes) || other.bytes == _this.bytes));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as ApiChatImage;
  return Object.hash(runtimeType,_this.url,_this.mime,_this.width,_this.height,_this.bytes);
}

@override
String toString() {
  final _this = this as ApiChatImage;
  return 'ApiChatImage(url: ${_this.url}, mime: ${_this.mime}, width: ${_this.width}, height: ${_this.height}, bytes: ${_this.bytes})';
}


}

/// @nodoc
abstract mixin class $ApiChatImageCopyWith<$Res>  {
  factory $ApiChatImageCopyWith(ApiChatImage value, $Res Function(ApiChatImage) _then) = _$ApiChatImageCopyWithImpl;
@useResult
$Res call({
 String url, String mime, int width, int height, int bytes
});




}
/// @nodoc
class _$ApiChatImageCopyWithImpl<$Res>
    implements $ApiChatImageCopyWith<$Res> {
  _$ApiChatImageCopyWithImpl(this._self, this._then);

  final ApiChatImage _self;
  final $Res Function(ApiChatImage) _then;

/// Create a copy of ApiChatImage
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? url = null,Object? mime = null,Object? width = null,Object? height = null,Object? bytes = null,}) {
  return _then(ApiChatImage(
url: null == url ? _self.url : url // ignore: cast_nullable_to_non_nullable
as String,mime: null == mime ? _self.mime : mime // ignore: cast_nullable_to_non_nullable
as String,width: null == width ? _self.width : width // ignore: cast_nullable_to_non_nullable
as int,height: null == height ? _self.height : height // ignore: cast_nullable_to_non_nullable
as int,bytes: null == bytes ? _self.bytes : bytes // ignore: cast_nullable_to_non_nullable
as int,
  ));
}

}


/// Adds pattern-matching-related methods to [ApiChatImage].
extension ApiChatImagePatterns on ApiChatImage {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _ApiChatImage value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _ApiChatImage() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _ApiChatImage value)  $default,){
final _that = this;
switch (_that) {
case _ApiChatImage():
return $default(_that);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _ApiChatImage value)?  $default,){
final _that = this;
switch (_that) {
case _ApiChatImage() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String url,  String mime,  int width,  int height,  int bytes)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _ApiChatImage() when $default != null:
return $default(_that.url,_that.mime,_that.width,_that.height,_that.bytes);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String url,  String mime,  int width,  int height,  int bytes)  $default,) {final _that = this;
switch (_that) {
case _ApiChatImage():
return $default(_that.url,_that.mime,_that.width,_that.height,_that.bytes);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String url,  String mime,  int width,  int height,  int bytes)?  $default,) {final _that = this;
switch (_that) {
case _ApiChatImage() when $default != null:
return $default(_that.url,_that.mime,_that.width,_that.height,_that.bytes);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _ApiChatImage implements ApiChatImage {
  const _ApiChatImage({required this.url, this.mime = '', this.width = 0, this.height = 0, this.bytes = 0});
  factory _ApiChatImage.fromJson(Map<String, dynamic> json) => _$ApiChatImageFromJson(json);

@override final  String url;
@override@JsonKey() final  String mime;
@override@JsonKey() final  int width;
@override@JsonKey() final  int height;
@override@JsonKey() final  int bytes;

/// Create a copy of ApiChatImage
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$ApiChatImageCopyWith<_ApiChatImage> get copyWith => __$ApiChatImageCopyWithImpl<_ApiChatImage>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$ApiChatImageToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _ApiChatImage&&(identical(other.url, url) || other.url == url)&&(identical(other.mime, mime) || other.mime == mime)&&(identical(other.width, width) || other.width == width)&&(identical(other.height, height) || other.height == height)&&(identical(other.bytes, bytes) || other.bytes == bytes));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,url,mime,width,height,bytes);
}

@override
String toString() {
    return 'ApiChatImage(url: $url, mime: $mime, width: $width, height: $height, bytes: $bytes)';
}


}

/// @nodoc
abstract mixin class _$ApiChatImageCopyWith<$Res> implements $ApiChatImageCopyWith<$Res> {
  factory _$ApiChatImageCopyWith(_ApiChatImage value, $Res Function(_ApiChatImage) _then) = __$ApiChatImageCopyWithImpl;
@override @useResult
$Res call({
 String url, String mime, int width, int height, int bytes
});




}
/// @nodoc
class __$ApiChatImageCopyWithImpl<$Res>
    implements _$ApiChatImageCopyWith<$Res> {
  __$ApiChatImageCopyWithImpl(this._self, this._then);

  final _ApiChatImage _self;
  final $Res Function(_ApiChatImage) _then;

/// Create a copy of ApiChatImage
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? url = null,Object? mime = null,Object? width = null,Object? height = null,Object? bytes = null,}) {
  return _then(_ApiChatImage(
url: null == url ? _self.url : url // ignore: cast_nullable_to_non_nullable
as String,mime: null == mime ? _self.mime : mime // ignore: cast_nullable_to_non_nullable
as String,width: null == width ? _self.width : width // ignore: cast_nullable_to_non_nullable
as int,height: null == height ? _self.height : height // ignore: cast_nullable_to_non_nullable
as int,bytes: null == bytes ? _self.bytes : bytes // ignore: cast_nullable_to_non_nullable
as int,
  ));
}


}


/// @nodoc
mixin _$ApiChatMessage {

 String get id; String get orderId;@ChatSenderRoleConverter() ChatSenderRole get senderRole; String get senderId; String get senderName;/// Isi teks; **kosong** untuk pesan gambar.
 String get body;/// Terisi hanya pada pesan gambar — lihat [ApiChatImage].
 ApiChatImage? get image; DateTime? get readAt; DateTime get createdAt;
/// Create a copy of ApiChatMessage
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ApiChatMessageCopyWith<ApiChatMessage> get copyWith => _$ApiChatMessageCopyWithImpl<ApiChatMessage>(this as ApiChatMessage, _$identity);

  /// Serializes this ApiChatMessage to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as ApiChatMessage;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is ApiChatMessage&&(identical(other.id, _this.id) || other.id == _this.id)&&(identical(other.orderId, _this.orderId) || other.orderId == _this.orderId)&&(identical(other.senderRole, _this.senderRole) || other.senderRole == _this.senderRole)&&(identical(other.senderId, _this.senderId) || other.senderId == _this.senderId)&&(identical(other.senderName, _this.senderName) || other.senderName == _this.senderName)&&(identical(other.body, _this.body) || other.body == _this.body)&&(identical(other.image, _this.image) || other.image == _this.image)&&(identical(other.readAt, _this.readAt) || other.readAt == _this.readAt)&&(identical(other.createdAt, _this.createdAt) || other.createdAt == _this.createdAt));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as ApiChatMessage;
  return Object.hash(runtimeType,_this.id,_this.orderId,_this.senderRole,_this.senderId,_this.senderName,_this.body,_this.image,_this.readAt,_this.createdAt);
}

@override
String toString() {
  final _this = this as ApiChatMessage;
  return 'ApiChatMessage(id: ${_this.id}, orderId: ${_this.orderId}, senderRole: ${_this.senderRole}, senderId: ${_this.senderId}, senderName: ${_this.senderName}, body: ${_this.body}, image: ${_this.image}, readAt: ${_this.readAt}, createdAt: ${_this.createdAt})';
}


}

/// @nodoc
abstract mixin class $ApiChatMessageCopyWith<$Res>  {
  factory $ApiChatMessageCopyWith(ApiChatMessage value, $Res Function(ApiChatMessage) _then) = _$ApiChatMessageCopyWithImpl;
@useResult
$Res call({
 String id, String orderId,@ChatSenderRoleConverter() ChatSenderRole senderRole, String senderId, String senderName, String body, ApiChatImage? image, DateTime? readAt, DateTime createdAt
});


$ApiChatImageCopyWith<$Res>? get image;

}
/// @nodoc
class _$ApiChatMessageCopyWithImpl<$Res>
    implements $ApiChatMessageCopyWith<$Res> {
  _$ApiChatMessageCopyWithImpl(this._self, this._then);

  final ApiChatMessage _self;
  final $Res Function(ApiChatMessage) _then;

/// Create a copy of ApiChatMessage
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? id = null,Object? orderId = null,Object? senderRole = null,Object? senderId = null,Object? senderName = null,Object? body = null,Object? image = freezed,Object? readAt = freezed,Object? createdAt = null,}) {
  return _then(ApiChatMessage(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,orderId: null == orderId ? _self.orderId : orderId // ignore: cast_nullable_to_non_nullable
as String,senderRole: null == senderRole ? _self.senderRole : senderRole // ignore: cast_nullable_to_non_nullable
as ChatSenderRole,senderId: null == senderId ? _self.senderId : senderId // ignore: cast_nullable_to_non_nullable
as String,senderName: null == senderName ? _self.senderName : senderName // ignore: cast_nullable_to_non_nullable
as String,body: null == body ? _self.body : body // ignore: cast_nullable_to_non_nullable
as String,image: freezed == image ? _self.image : image // ignore: cast_nullable_to_non_nullable
as ApiChatImage?,readAt: freezed == readAt ? _self.readAt : readAt // ignore: cast_nullable_to_non_nullable
as DateTime?,createdAt: null == createdAt ? _self.createdAt : createdAt // ignore: cast_nullable_to_non_nullable
as DateTime,
  ));
}
/// Create a copy of ApiChatMessage
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$ApiChatImageCopyWith<$Res>? get image {
    if (_self.image == null) {
    return null;
  }

  return $ApiChatImageCopyWith<$Res>(_self.image!, (value) {
    return _then(_self.copyWith(image: value));
  });
}
}


/// Adds pattern-matching-related methods to [ApiChatMessage].
extension ApiChatMessagePatterns on ApiChatMessage {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _ApiChatMessage value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _ApiChatMessage() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _ApiChatMessage value)  $default,){
final _that = this;
switch (_that) {
case _ApiChatMessage():
return $default(_that);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _ApiChatMessage value)?  $default,){
final _that = this;
switch (_that) {
case _ApiChatMessage() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String id,  String orderId, @ChatSenderRoleConverter()  ChatSenderRole senderRole,  String senderId,  String senderName,  String body,  ApiChatImage? image,  DateTime? readAt,  DateTime createdAt)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _ApiChatMessage() when $default != null:
return $default(_that.id,_that.orderId,_that.senderRole,_that.senderId,_that.senderName,_that.body,_that.image,_that.readAt,_that.createdAt);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String id,  String orderId, @ChatSenderRoleConverter()  ChatSenderRole senderRole,  String senderId,  String senderName,  String body,  ApiChatImage? image,  DateTime? readAt,  DateTime createdAt)  $default,) {final _that = this;
switch (_that) {
case _ApiChatMessage():
return $default(_that.id,_that.orderId,_that.senderRole,_that.senderId,_that.senderName,_that.body,_that.image,_that.readAt,_that.createdAt);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String id,  String orderId, @ChatSenderRoleConverter()  ChatSenderRole senderRole,  String senderId,  String senderName,  String body,  ApiChatImage? image,  DateTime? readAt,  DateTime createdAt)?  $default,) {final _that = this;
switch (_that) {
case _ApiChatMessage() when $default != null:
return $default(_that.id,_that.orderId,_that.senderRole,_that.senderId,_that.senderName,_that.body,_that.image,_that.readAt,_that.createdAt);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _ApiChatMessage implements ApiChatMessage {
  const _ApiChatMessage({required this.id, required this.orderId, @ChatSenderRoleConverter() required this.senderRole, this.senderId = '', this.senderName = '', required this.body, this.image, this.readAt, required this.createdAt});
  factory _ApiChatMessage.fromJson(Map<String, dynamic> json) => _$ApiChatMessageFromJson(json);

@override final  String id;
@override final  String orderId;
@override@ChatSenderRoleConverter() final  ChatSenderRole senderRole;
@override@JsonKey() final  String senderId;
@override@JsonKey() final  String senderName;
/// Isi teks; **kosong** untuk pesan gambar.
@override final  String body;
/// Terisi hanya pada pesan gambar — lihat [ApiChatImage].
@override final  ApiChatImage? image;
@override final  DateTime? readAt;
@override final  DateTime createdAt;

/// Create a copy of ApiChatMessage
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$ApiChatMessageCopyWith<_ApiChatMessage> get copyWith => __$ApiChatMessageCopyWithImpl<_ApiChatMessage>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$ApiChatMessageToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _ApiChatMessage&&(identical(other.id, id) || other.id == id)&&(identical(other.orderId, orderId) || other.orderId == orderId)&&(identical(other.senderRole, senderRole) || other.senderRole == senderRole)&&(identical(other.senderId, senderId) || other.senderId == senderId)&&(identical(other.senderName, senderName) || other.senderName == senderName)&&(identical(other.body, body) || other.body == body)&&(identical(other.image, image) || other.image == image)&&(identical(other.readAt, readAt) || other.readAt == readAt)&&(identical(other.createdAt, createdAt) || other.createdAt == createdAt));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,id,orderId,senderRole,senderId,senderName,body,image,readAt,createdAt);
}

@override
String toString() {
    return 'ApiChatMessage(id: $id, orderId: $orderId, senderRole: $senderRole, senderId: $senderId, senderName: $senderName, body: $body, image: $image, readAt: $readAt, createdAt: $createdAt)';
}


}

/// @nodoc
abstract mixin class _$ApiChatMessageCopyWith<$Res> implements $ApiChatMessageCopyWith<$Res> {
  factory _$ApiChatMessageCopyWith(_ApiChatMessage value, $Res Function(_ApiChatMessage) _then) = __$ApiChatMessageCopyWithImpl;
@override @useResult
$Res call({
 String id, String orderId,@ChatSenderRoleConverter() ChatSenderRole senderRole, String senderId, String senderName, String body, ApiChatImage? image, DateTime? readAt, DateTime createdAt
});


@override $ApiChatImageCopyWith<$Res>? get image;

}
/// @nodoc
class __$ApiChatMessageCopyWithImpl<$Res>
    implements _$ApiChatMessageCopyWith<$Res> {
  __$ApiChatMessageCopyWithImpl(this._self, this._then);

  final _ApiChatMessage _self;
  final $Res Function(_ApiChatMessage) _then;

/// Create a copy of ApiChatMessage
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? id = null,Object? orderId = null,Object? senderRole = null,Object? senderId = null,Object? senderName = null,Object? body = null,Object? image = freezed,Object? readAt = freezed,Object? createdAt = null,}) {
  return _then(_ApiChatMessage(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,orderId: null == orderId ? _self.orderId : orderId // ignore: cast_nullable_to_non_nullable
as String,senderRole: null == senderRole ? _self.senderRole : senderRole // ignore: cast_nullable_to_non_nullable
as ChatSenderRole,senderId: null == senderId ? _self.senderId : senderId // ignore: cast_nullable_to_non_nullable
as String,senderName: null == senderName ? _self.senderName : senderName // ignore: cast_nullable_to_non_nullable
as String,body: null == body ? _self.body : body // ignore: cast_nullable_to_non_nullable
as String,image: freezed == image ? _self.image : image // ignore: cast_nullable_to_non_nullable
as ApiChatImage?,readAt: freezed == readAt ? _self.readAt : readAt // ignore: cast_nullable_to_non_nullable
as DateTime?,createdAt: null == createdAt ? _self.createdAt : createdAt // ignore: cast_nullable_to_non_nullable
as DateTime,
  ));
}

/// Create a copy of ApiChatMessage
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$ApiChatImageCopyWith<$Res>? get image {
    if (_self.image == null) {
    return null;
  }

  return $ApiChatImageCopyWith<$Res>(_self.image!, (value) {
    return _then(_self.copyWith(image: value));
  });
}
}


/// @nodoc
mixin _$ApiOrderTracking {

 String get orderId;@OrderStatusConverter() OrderStatus get status; ApiDriverSummary? get driver; ApiDriverLocation? get driverLocation; ApiRoute? get route; ApiRouteProgress? get progress; ApiChannelInfo? get channel;
/// Create a copy of ApiOrderTracking
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ApiOrderTrackingCopyWith<ApiOrderTracking> get copyWith => _$ApiOrderTrackingCopyWithImpl<ApiOrderTracking>(this as ApiOrderTracking, _$identity);

  /// Serializes this ApiOrderTracking to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as ApiOrderTracking;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is ApiOrderTracking&&(identical(other.orderId, _this.orderId) || other.orderId == _this.orderId)&&(identical(other.status, _this.status) || other.status == _this.status)&&(identical(other.driver, _this.driver) || other.driver == _this.driver)&&(identical(other.driverLocation, _this.driverLocation) || other.driverLocation == _this.driverLocation)&&(identical(other.route, _this.route) || other.route == _this.route)&&(identical(other.progress, _this.progress) || other.progress == _this.progress)&&(identical(other.channel, _this.channel) || other.channel == _this.channel));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as ApiOrderTracking;
  return Object.hash(runtimeType,_this.orderId,_this.status,_this.driver,_this.driverLocation,_this.route,_this.progress,_this.channel);
}

@override
String toString() {
  final _this = this as ApiOrderTracking;
  return 'ApiOrderTracking(orderId: ${_this.orderId}, status: ${_this.status}, driver: ${_this.driver}, driverLocation: ${_this.driverLocation}, route: ${_this.route}, progress: ${_this.progress}, channel: ${_this.channel})';
}


}

/// @nodoc
abstract mixin class $ApiOrderTrackingCopyWith<$Res>  {
  factory $ApiOrderTrackingCopyWith(ApiOrderTracking value, $Res Function(ApiOrderTracking) _then) = _$ApiOrderTrackingCopyWithImpl;
@useResult
$Res call({
 String orderId,@OrderStatusConverter() OrderStatus status, ApiDriverSummary? driver, ApiDriverLocation? driverLocation, ApiRoute? route, ApiRouteProgress? progress, ApiChannelInfo? channel
});


$ApiDriverSummaryCopyWith<$Res>? get driver;$ApiDriverLocationCopyWith<$Res>? get driverLocation;$ApiRouteCopyWith<$Res>? get route;$ApiRouteProgressCopyWith<$Res>? get progress;$ApiChannelInfoCopyWith<$Res>? get channel;

}
/// @nodoc
class _$ApiOrderTrackingCopyWithImpl<$Res>
    implements $ApiOrderTrackingCopyWith<$Res> {
  _$ApiOrderTrackingCopyWithImpl(this._self, this._then);

  final ApiOrderTracking _self;
  final $Res Function(ApiOrderTracking) _then;

/// Create a copy of ApiOrderTracking
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? orderId = null,Object? status = null,Object? driver = freezed,Object? driverLocation = freezed,Object? route = freezed,Object? progress = freezed,Object? channel = freezed,}) {
  return _then(ApiOrderTracking(
orderId: null == orderId ? _self.orderId : orderId // ignore: cast_nullable_to_non_nullable
as String,status: null == status ? _self.status : status // ignore: cast_nullable_to_non_nullable
as OrderStatus,driver: freezed == driver ? _self.driver : driver // ignore: cast_nullable_to_non_nullable
as ApiDriverSummary?,driverLocation: freezed == driverLocation ? _self.driverLocation : driverLocation // ignore: cast_nullable_to_non_nullable
as ApiDriverLocation?,route: freezed == route ? _self.route : route // ignore: cast_nullable_to_non_nullable
as ApiRoute?,progress: freezed == progress ? _self.progress : progress // ignore: cast_nullable_to_non_nullable
as ApiRouteProgress?,channel: freezed == channel ? _self.channel : channel // ignore: cast_nullable_to_non_nullable
as ApiChannelInfo?,
  ));
}
/// Create a copy of ApiOrderTracking
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$ApiDriverSummaryCopyWith<$Res>? get driver {
    if (_self.driver == null) {
    return null;
  }

  return $ApiDriverSummaryCopyWith<$Res>(_self.driver!, (value) {
    return _then(_self.copyWith(driver: value));
  });
}/// Create a copy of ApiOrderTracking
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$ApiDriverLocationCopyWith<$Res>? get driverLocation {
    if (_self.driverLocation == null) {
    return null;
  }

  return $ApiDriverLocationCopyWith<$Res>(_self.driverLocation!, (value) {
    return _then(_self.copyWith(driverLocation: value));
  });
}/// Create a copy of ApiOrderTracking
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$ApiRouteCopyWith<$Res>? get route {
    if (_self.route == null) {
    return null;
  }

  return $ApiRouteCopyWith<$Res>(_self.route!, (value) {
    return _then(_self.copyWith(route: value));
  });
}/// Create a copy of ApiOrderTracking
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$ApiRouteProgressCopyWith<$Res>? get progress {
    if (_self.progress == null) {
    return null;
  }

  return $ApiRouteProgressCopyWith<$Res>(_self.progress!, (value) {
    return _then(_self.copyWith(progress: value));
  });
}/// Create a copy of ApiOrderTracking
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$ApiChannelInfoCopyWith<$Res>? get channel {
    if (_self.channel == null) {
    return null;
  }

  return $ApiChannelInfoCopyWith<$Res>(_self.channel!, (value) {
    return _then(_self.copyWith(channel: value));
  });
}
}


/// Adds pattern-matching-related methods to [ApiOrderTracking].
extension ApiOrderTrackingPatterns on ApiOrderTracking {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _ApiOrderTracking value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _ApiOrderTracking() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _ApiOrderTracking value)  $default,){
final _that = this;
switch (_that) {
case _ApiOrderTracking():
return $default(_that);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _ApiOrderTracking value)?  $default,){
final _that = this;
switch (_that) {
case _ApiOrderTracking() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String orderId, @OrderStatusConverter()  OrderStatus status,  ApiDriverSummary? driver,  ApiDriverLocation? driverLocation,  ApiRoute? route,  ApiRouteProgress? progress,  ApiChannelInfo? channel)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _ApiOrderTracking() when $default != null:
return $default(_that.orderId,_that.status,_that.driver,_that.driverLocation,_that.route,_that.progress,_that.channel);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String orderId, @OrderStatusConverter()  OrderStatus status,  ApiDriverSummary? driver,  ApiDriverLocation? driverLocation,  ApiRoute? route,  ApiRouteProgress? progress,  ApiChannelInfo? channel)  $default,) {final _that = this;
switch (_that) {
case _ApiOrderTracking():
return $default(_that.orderId,_that.status,_that.driver,_that.driverLocation,_that.route,_that.progress,_that.channel);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String orderId, @OrderStatusConverter()  OrderStatus status,  ApiDriverSummary? driver,  ApiDriverLocation? driverLocation,  ApiRoute? route,  ApiRouteProgress? progress,  ApiChannelInfo? channel)?  $default,) {final _that = this;
switch (_that) {
case _ApiOrderTracking() when $default != null:
return $default(_that.orderId,_that.status,_that.driver,_that.driverLocation,_that.route,_that.progress,_that.channel);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _ApiOrderTracking implements ApiOrderTracking {
  const _ApiOrderTracking({required this.orderId, @OrderStatusConverter() required this.status, this.driver, this.driverLocation, this.route, this.progress, this.channel});
  factory _ApiOrderTracking.fromJson(Map<String, dynamic> json) => _$ApiOrderTrackingFromJson(json);

@override final  String orderId;
@override@OrderStatusConverter() final  OrderStatus status;
@override final  ApiDriverSummary? driver;
@override final  ApiDriverLocation? driverLocation;
@override final  ApiRoute? route;
@override final  ApiRouteProgress? progress;
@override final  ApiChannelInfo? channel;

/// Create a copy of ApiOrderTracking
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$ApiOrderTrackingCopyWith<_ApiOrderTracking> get copyWith => __$ApiOrderTrackingCopyWithImpl<_ApiOrderTracking>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$ApiOrderTrackingToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _ApiOrderTracking&&(identical(other.orderId, orderId) || other.orderId == orderId)&&(identical(other.status, status) || other.status == status)&&(identical(other.driver, driver) || other.driver == driver)&&(identical(other.driverLocation, driverLocation) || other.driverLocation == driverLocation)&&(identical(other.route, route) || other.route == route)&&(identical(other.progress, progress) || other.progress == progress)&&(identical(other.channel, channel) || other.channel == channel));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,orderId,status,driver,driverLocation,route,progress,channel);
}

@override
String toString() {
    return 'ApiOrderTracking(orderId: $orderId, status: $status, driver: $driver, driverLocation: $driverLocation, route: $route, progress: $progress, channel: $channel)';
}


}

/// @nodoc
abstract mixin class _$ApiOrderTrackingCopyWith<$Res> implements $ApiOrderTrackingCopyWith<$Res> {
  factory _$ApiOrderTrackingCopyWith(_ApiOrderTracking value, $Res Function(_ApiOrderTracking) _then) = __$ApiOrderTrackingCopyWithImpl;
@override @useResult
$Res call({
 String orderId,@OrderStatusConverter() OrderStatus status, ApiDriverSummary? driver, ApiDriverLocation? driverLocation, ApiRoute? route, ApiRouteProgress? progress, ApiChannelInfo? channel
});


@override $ApiDriverSummaryCopyWith<$Res>? get driver;@override $ApiDriverLocationCopyWith<$Res>? get driverLocation;@override $ApiRouteCopyWith<$Res>? get route;@override $ApiRouteProgressCopyWith<$Res>? get progress;@override $ApiChannelInfoCopyWith<$Res>? get channel;

}
/// @nodoc
class __$ApiOrderTrackingCopyWithImpl<$Res>
    implements _$ApiOrderTrackingCopyWith<$Res> {
  __$ApiOrderTrackingCopyWithImpl(this._self, this._then);

  final _ApiOrderTracking _self;
  final $Res Function(_ApiOrderTracking) _then;

/// Create a copy of ApiOrderTracking
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? orderId = null,Object? status = null,Object? driver = freezed,Object? driverLocation = freezed,Object? route = freezed,Object? progress = freezed,Object? channel = freezed,}) {
  return _then(_ApiOrderTracking(
orderId: null == orderId ? _self.orderId : orderId // ignore: cast_nullable_to_non_nullable
as String,status: null == status ? _self.status : status // ignore: cast_nullable_to_non_nullable
as OrderStatus,driver: freezed == driver ? _self.driver : driver // ignore: cast_nullable_to_non_nullable
as ApiDriverSummary?,driverLocation: freezed == driverLocation ? _self.driverLocation : driverLocation // ignore: cast_nullable_to_non_nullable
as ApiDriverLocation?,route: freezed == route ? _self.route : route // ignore: cast_nullable_to_non_nullable
as ApiRoute?,progress: freezed == progress ? _self.progress : progress // ignore: cast_nullable_to_non_nullable
as ApiRouteProgress?,channel: freezed == channel ? _self.channel : channel // ignore: cast_nullable_to_non_nullable
as ApiChannelInfo?,
  ));
}

/// Create a copy of ApiOrderTracking
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$ApiDriverSummaryCopyWith<$Res>? get driver {
    if (_self.driver == null) {
    return null;
  }

  return $ApiDriverSummaryCopyWith<$Res>(_self.driver!, (value) {
    return _then(_self.copyWith(driver: value));
  });
}/// Create a copy of ApiOrderTracking
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$ApiDriverLocationCopyWith<$Res>? get driverLocation {
    if (_self.driverLocation == null) {
    return null;
  }

  return $ApiDriverLocationCopyWith<$Res>(_self.driverLocation!, (value) {
    return _then(_self.copyWith(driverLocation: value));
  });
}/// Create a copy of ApiOrderTracking
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$ApiRouteCopyWith<$Res>? get route {
    if (_self.route == null) {
    return null;
  }

  return $ApiRouteCopyWith<$Res>(_self.route!, (value) {
    return _then(_self.copyWith(route: value));
  });
}/// Create a copy of ApiOrderTracking
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$ApiRouteProgressCopyWith<$Res>? get progress {
    if (_self.progress == null) {
    return null;
  }

  return $ApiRouteProgressCopyWith<$Res>(_self.progress!, (value) {
    return _then(_self.copyWith(progress: value));
  });
}/// Create a copy of ApiOrderTracking
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$ApiChannelInfoCopyWith<$Res>? get channel {
    if (_self.channel == null) {
    return null;
  }

  return $ApiChannelInfoCopyWith<$Res>(_self.channel!, (value) {
    return _then(_self.copyWith(channel: value));
  });
}
}


/// @nodoc
mixin _$ApiPaymentMethod {

 String get id; String get name; String get description; int? get balance; bool get available;
/// Create a copy of ApiPaymentMethod
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ApiPaymentMethodCopyWith<ApiPaymentMethod> get copyWith => _$ApiPaymentMethodCopyWithImpl<ApiPaymentMethod>(this as ApiPaymentMethod, _$identity);

  /// Serializes this ApiPaymentMethod to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as ApiPaymentMethod;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is ApiPaymentMethod&&(identical(other.id, _this.id) || other.id == _this.id)&&(identical(other.name, _this.name) || other.name == _this.name)&&(identical(other.description, _this.description) || other.description == _this.description)&&(identical(other.balance, _this.balance) || other.balance == _this.balance)&&(identical(other.available, _this.available) || other.available == _this.available));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as ApiPaymentMethod;
  return Object.hash(runtimeType,_this.id,_this.name,_this.description,_this.balance,_this.available);
}

@override
String toString() {
  final _this = this as ApiPaymentMethod;
  return 'ApiPaymentMethod(id: ${_this.id}, name: ${_this.name}, description: ${_this.description}, balance: ${_this.balance}, available: ${_this.available})';
}


}

/// @nodoc
abstract mixin class $ApiPaymentMethodCopyWith<$Res>  {
  factory $ApiPaymentMethodCopyWith(ApiPaymentMethod value, $Res Function(ApiPaymentMethod) _then) = _$ApiPaymentMethodCopyWithImpl;
@useResult
$Res call({
 String id, String name, String description, int? balance, bool available
});




}
/// @nodoc
class _$ApiPaymentMethodCopyWithImpl<$Res>
    implements $ApiPaymentMethodCopyWith<$Res> {
  _$ApiPaymentMethodCopyWithImpl(this._self, this._then);

  final ApiPaymentMethod _self;
  final $Res Function(ApiPaymentMethod) _then;

/// Create a copy of ApiPaymentMethod
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? id = null,Object? name = null,Object? description = null,Object? balance = freezed,Object? available = null,}) {
  return _then(ApiPaymentMethod(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,name: null == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String,description: null == description ? _self.description : description // ignore: cast_nullable_to_non_nullable
as String,balance: freezed == balance ? _self.balance : balance // ignore: cast_nullable_to_non_nullable
as int?,available: null == available ? _self.available : available // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}

}


/// Adds pattern-matching-related methods to [ApiPaymentMethod].
extension ApiPaymentMethodPatterns on ApiPaymentMethod {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _ApiPaymentMethod value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _ApiPaymentMethod() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _ApiPaymentMethod value)  $default,){
final _that = this;
switch (_that) {
case _ApiPaymentMethod():
return $default(_that);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _ApiPaymentMethod value)?  $default,){
final _that = this;
switch (_that) {
case _ApiPaymentMethod() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String id,  String name,  String description,  int? balance,  bool available)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _ApiPaymentMethod() when $default != null:
return $default(_that.id,_that.name,_that.description,_that.balance,_that.available);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String id,  String name,  String description,  int? balance,  bool available)  $default,) {final _that = this;
switch (_that) {
case _ApiPaymentMethod():
return $default(_that.id,_that.name,_that.description,_that.balance,_that.available);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String id,  String name,  String description,  int? balance,  bool available)?  $default,) {final _that = this;
switch (_that) {
case _ApiPaymentMethod() when $default != null:
return $default(_that.id,_that.name,_that.description,_that.balance,_that.available);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _ApiPaymentMethod implements ApiPaymentMethod {
  const _ApiPaymentMethod({required this.id, required this.name, this.description = '', this.balance, this.available = true});
  factory _ApiPaymentMethod.fromJson(Map<String, dynamic> json) => _$ApiPaymentMethodFromJson(json);

@override final  String id;
@override final  String name;
@override@JsonKey() final  String description;
@override final  int? balance;
@override@JsonKey() final  bool available;

/// Create a copy of ApiPaymentMethod
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$ApiPaymentMethodCopyWith<_ApiPaymentMethod> get copyWith => __$ApiPaymentMethodCopyWithImpl<_ApiPaymentMethod>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$ApiPaymentMethodToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _ApiPaymentMethod&&(identical(other.id, id) || other.id == id)&&(identical(other.name, name) || other.name == name)&&(identical(other.description, description) || other.description == description)&&(identical(other.balance, balance) || other.balance == balance)&&(identical(other.available, available) || other.available == available));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,id,name,description,balance,available);
}

@override
String toString() {
    return 'ApiPaymentMethod(id: $id, name: $name, description: $description, balance: $balance, available: $available)';
}


}

/// @nodoc
abstract mixin class _$ApiPaymentMethodCopyWith<$Res> implements $ApiPaymentMethodCopyWith<$Res> {
  factory _$ApiPaymentMethodCopyWith(_ApiPaymentMethod value, $Res Function(_ApiPaymentMethod) _then) = __$ApiPaymentMethodCopyWithImpl;
@override @useResult
$Res call({
 String id, String name, String description, int? balance, bool available
});




}
/// @nodoc
class __$ApiPaymentMethodCopyWithImpl<$Res>
    implements _$ApiPaymentMethodCopyWith<$Res> {
  __$ApiPaymentMethodCopyWithImpl(this._self, this._then);

  final _ApiPaymentMethod _self;
  final $Res Function(_ApiPaymentMethod) _then;

/// Create a copy of ApiPaymentMethod
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? id = null,Object? name = null,Object? description = null,Object? balance = freezed,Object? available = null,}) {
  return _then(_ApiPaymentMethod(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,name: null == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String,description: null == description ? _self.description : description // ignore: cast_nullable_to_non_nullable
as String,balance: freezed == balance ? _self.balance : balance // ignore: cast_nullable_to_non_nullable
as int?,available: null == available ? _self.available : available // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}


}


/// @nodoc
mixin _$ApiVoucher {

 String get id; String get code; String get description; String get type; int get value; int? get maxDiscount; int get minFare; int get quota; int get usedCount; DateTime? get startsAt; DateTime? get endsAt; bool get isActive;/// Diskon rupiah untuk tarif yang dikirim di `GET /vouchers/available?fare=`.
/// `null` kalau pemanggilan tanpa tarif (layar Promo) — server memang tidak
/// menghitung diskon sebelum tarifnya diketahui; tampilkan manfaat voucher
/// apa adanya lewat `formatVoucherBenefit`.
 int? get discount;
/// Create a copy of ApiVoucher
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ApiVoucherCopyWith<ApiVoucher> get copyWith => _$ApiVoucherCopyWithImpl<ApiVoucher>(this as ApiVoucher, _$identity);

  /// Serializes this ApiVoucher to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as ApiVoucher;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is ApiVoucher&&(identical(other.id, _this.id) || other.id == _this.id)&&(identical(other.code, _this.code) || other.code == _this.code)&&(identical(other.description, _this.description) || other.description == _this.description)&&(identical(other.type, _this.type) || other.type == _this.type)&&(identical(other.value, _this.value) || other.value == _this.value)&&(identical(other.maxDiscount, _this.maxDiscount) || other.maxDiscount == _this.maxDiscount)&&(identical(other.minFare, _this.minFare) || other.minFare == _this.minFare)&&(identical(other.quota, _this.quota) || other.quota == _this.quota)&&(identical(other.usedCount, _this.usedCount) || other.usedCount == _this.usedCount)&&(identical(other.startsAt, _this.startsAt) || other.startsAt == _this.startsAt)&&(identical(other.endsAt, _this.endsAt) || other.endsAt == _this.endsAt)&&(identical(other.isActive, _this.isActive) || other.isActive == _this.isActive)&&(identical(other.discount, _this.discount) || other.discount == _this.discount));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as ApiVoucher;
  return Object.hash(runtimeType,_this.id,_this.code,_this.description,_this.type,_this.value,_this.maxDiscount,_this.minFare,_this.quota,_this.usedCount,_this.startsAt,_this.endsAt,_this.isActive,_this.discount);
}

@override
String toString() {
  final _this = this as ApiVoucher;
  return 'ApiVoucher(id: ${_this.id}, code: ${_this.code}, description: ${_this.description}, type: ${_this.type}, value: ${_this.value}, maxDiscount: ${_this.maxDiscount}, minFare: ${_this.minFare}, quota: ${_this.quota}, usedCount: ${_this.usedCount}, startsAt: ${_this.startsAt}, endsAt: ${_this.endsAt}, isActive: ${_this.isActive}, discount: ${_this.discount})';
}


}

/// @nodoc
abstract mixin class $ApiVoucherCopyWith<$Res>  {
  factory $ApiVoucherCopyWith(ApiVoucher value, $Res Function(ApiVoucher) _then) = _$ApiVoucherCopyWithImpl;
@useResult
$Res call({
 String id, String code, String description, String type, int value, int? maxDiscount, int minFare, int quota, int usedCount, DateTime? startsAt, DateTime? endsAt, bool isActive, int? discount
});




}
/// @nodoc
class _$ApiVoucherCopyWithImpl<$Res>
    implements $ApiVoucherCopyWith<$Res> {
  _$ApiVoucherCopyWithImpl(this._self, this._then);

  final ApiVoucher _self;
  final $Res Function(ApiVoucher) _then;

/// Create a copy of ApiVoucher
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? id = null,Object? code = null,Object? description = null,Object? type = null,Object? value = null,Object? maxDiscount = freezed,Object? minFare = null,Object? quota = null,Object? usedCount = null,Object? startsAt = freezed,Object? endsAt = freezed,Object? isActive = null,Object? discount = freezed,}) {
  return _then(ApiVoucher(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,code: null == code ? _self.code : code // ignore: cast_nullable_to_non_nullable
as String,description: null == description ? _self.description : description // ignore: cast_nullable_to_non_nullable
as String,type: null == type ? _self.type : type // ignore: cast_nullable_to_non_nullable
as String,value: null == value ? _self.value : value // ignore: cast_nullable_to_non_nullable
as int,maxDiscount: freezed == maxDiscount ? _self.maxDiscount : maxDiscount // ignore: cast_nullable_to_non_nullable
as int?,minFare: null == minFare ? _self.minFare : minFare // ignore: cast_nullable_to_non_nullable
as int,quota: null == quota ? _self.quota : quota // ignore: cast_nullable_to_non_nullable
as int,usedCount: null == usedCount ? _self.usedCount : usedCount // ignore: cast_nullable_to_non_nullable
as int,startsAt: freezed == startsAt ? _self.startsAt : startsAt // ignore: cast_nullable_to_non_nullable
as DateTime?,endsAt: freezed == endsAt ? _self.endsAt : endsAt // ignore: cast_nullable_to_non_nullable
as DateTime?,isActive: null == isActive ? _self.isActive : isActive // ignore: cast_nullable_to_non_nullable
as bool,discount: freezed == discount ? _self.discount : discount // ignore: cast_nullable_to_non_nullable
as int?,
  ));
}

}


/// Adds pattern-matching-related methods to [ApiVoucher].
extension ApiVoucherPatterns on ApiVoucher {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _ApiVoucher value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _ApiVoucher() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _ApiVoucher value)  $default,){
final _that = this;
switch (_that) {
case _ApiVoucher():
return $default(_that);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _ApiVoucher value)?  $default,){
final _that = this;
switch (_that) {
case _ApiVoucher() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String id,  String code,  String description,  String type,  int value,  int? maxDiscount,  int minFare,  int quota,  int usedCount,  DateTime? startsAt,  DateTime? endsAt,  bool isActive,  int? discount)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _ApiVoucher() when $default != null:
return $default(_that.id,_that.code,_that.description,_that.type,_that.value,_that.maxDiscount,_that.minFare,_that.quota,_that.usedCount,_that.startsAt,_that.endsAt,_that.isActive,_that.discount);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String id,  String code,  String description,  String type,  int value,  int? maxDiscount,  int minFare,  int quota,  int usedCount,  DateTime? startsAt,  DateTime? endsAt,  bool isActive,  int? discount)  $default,) {final _that = this;
switch (_that) {
case _ApiVoucher():
return $default(_that.id,_that.code,_that.description,_that.type,_that.value,_that.maxDiscount,_that.minFare,_that.quota,_that.usedCount,_that.startsAt,_that.endsAt,_that.isActive,_that.discount);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String id,  String code,  String description,  String type,  int value,  int? maxDiscount,  int minFare,  int quota,  int usedCount,  DateTime? startsAt,  DateTime? endsAt,  bool isActive,  int? discount)?  $default,) {final _that = this;
switch (_that) {
case _ApiVoucher() when $default != null:
return $default(_that.id,_that.code,_that.description,_that.type,_that.value,_that.maxDiscount,_that.minFare,_that.quota,_that.usedCount,_that.startsAt,_that.endsAt,_that.isActive,_that.discount);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _ApiVoucher implements ApiVoucher {
  const _ApiVoucher({required this.id, required this.code, this.description = '', this.type = 'fixed', this.value = 0, this.maxDiscount, this.minFare = 0, this.quota = 0, this.usedCount = 0, this.startsAt, this.endsAt, this.isActive = true, this.discount});
  factory _ApiVoucher.fromJson(Map<String, dynamic> json) => _$ApiVoucherFromJson(json);

@override final  String id;
@override final  String code;
@override@JsonKey() final  String description;
@override@JsonKey() final  String type;
@override@JsonKey() final  int value;
@override final  int? maxDiscount;
@override@JsonKey() final  int minFare;
@override@JsonKey() final  int quota;
@override@JsonKey() final  int usedCount;
@override final  DateTime? startsAt;
@override final  DateTime? endsAt;
@override@JsonKey() final  bool isActive;
/// Diskon rupiah untuk tarif yang dikirim di `GET /vouchers/available?fare=`.
/// `null` kalau pemanggilan tanpa tarif (layar Promo) — server memang tidak
/// menghitung diskon sebelum tarifnya diketahui; tampilkan manfaat voucher
/// apa adanya lewat `formatVoucherBenefit`.
@override final  int? discount;

/// Create a copy of ApiVoucher
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$ApiVoucherCopyWith<_ApiVoucher> get copyWith => __$ApiVoucherCopyWithImpl<_ApiVoucher>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$ApiVoucherToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _ApiVoucher&&(identical(other.id, id) || other.id == id)&&(identical(other.code, code) || other.code == code)&&(identical(other.description, description) || other.description == description)&&(identical(other.type, type) || other.type == type)&&(identical(other.value, value) || other.value == value)&&(identical(other.maxDiscount, maxDiscount) || other.maxDiscount == maxDiscount)&&(identical(other.minFare, minFare) || other.minFare == minFare)&&(identical(other.quota, quota) || other.quota == quota)&&(identical(other.usedCount, usedCount) || other.usedCount == usedCount)&&(identical(other.startsAt, startsAt) || other.startsAt == startsAt)&&(identical(other.endsAt, endsAt) || other.endsAt == endsAt)&&(identical(other.isActive, isActive) || other.isActive == isActive)&&(identical(other.discount, discount) || other.discount == discount));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,id,code,description,type,value,maxDiscount,minFare,quota,usedCount,startsAt,endsAt,isActive,discount);
}

@override
String toString() {
    return 'ApiVoucher(id: $id, code: $code, description: $description, type: $type, value: $value, maxDiscount: $maxDiscount, minFare: $minFare, quota: $quota, usedCount: $usedCount, startsAt: $startsAt, endsAt: $endsAt, isActive: $isActive, discount: $discount)';
}


}

/// @nodoc
abstract mixin class _$ApiVoucherCopyWith<$Res> implements $ApiVoucherCopyWith<$Res> {
  factory _$ApiVoucherCopyWith(_ApiVoucher value, $Res Function(_ApiVoucher) _then) = __$ApiVoucherCopyWithImpl;
@override @useResult
$Res call({
 String id, String code, String description, String type, int value, int? maxDiscount, int minFare, int quota, int usedCount, DateTime? startsAt, DateTime? endsAt, bool isActive, int? discount
});




}
/// @nodoc
class __$ApiVoucherCopyWithImpl<$Res>
    implements _$ApiVoucherCopyWith<$Res> {
  __$ApiVoucherCopyWithImpl(this._self, this._then);

  final _ApiVoucher _self;
  final $Res Function(_ApiVoucher) _then;

/// Create a copy of ApiVoucher
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? id = null,Object? code = null,Object? description = null,Object? type = null,Object? value = null,Object? maxDiscount = freezed,Object? minFare = null,Object? quota = null,Object? usedCount = null,Object? startsAt = freezed,Object? endsAt = freezed,Object? isActive = null,Object? discount = freezed,}) {
  return _then(_ApiVoucher(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,code: null == code ? _self.code : code // ignore: cast_nullable_to_non_nullable
as String,description: null == description ? _self.description : description // ignore: cast_nullable_to_non_nullable
as String,type: null == type ? _self.type : type // ignore: cast_nullable_to_non_nullable
as String,value: null == value ? _self.value : value // ignore: cast_nullable_to_non_nullable
as int,maxDiscount: freezed == maxDiscount ? _self.maxDiscount : maxDiscount // ignore: cast_nullable_to_non_nullable
as int?,minFare: null == minFare ? _self.minFare : minFare // ignore: cast_nullable_to_non_nullable
as int,quota: null == quota ? _self.quota : quota // ignore: cast_nullable_to_non_nullable
as int,usedCount: null == usedCount ? _self.usedCount : usedCount // ignore: cast_nullable_to_non_nullable
as int,startsAt: freezed == startsAt ? _self.startsAt : startsAt // ignore: cast_nullable_to_non_nullable
as DateTime?,endsAt: freezed == endsAt ? _self.endsAt : endsAt // ignore: cast_nullable_to_non_nullable
as DateTime?,isActive: null == isActive ? _self.isActive : isActive // ignore: cast_nullable_to_non_nullable
as bool,discount: freezed == discount ? _self.discount : discount // ignore: cast_nullable_to_non_nullable
as int?,
  ));
}


}


/// @nodoc
mixin _$ApiFareEstimate {

 int get baseFare; int get distanceFare; int get subtotal; int get platformFee; int get discount; int get total; String get serviceType; int get distanceMeters; String get currency; String? get voucherCode;
/// Create a copy of ApiFareEstimate
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ApiFareEstimateCopyWith<ApiFareEstimate> get copyWith => _$ApiFareEstimateCopyWithImpl<ApiFareEstimate>(this as ApiFareEstimate, _$identity);

  /// Serializes this ApiFareEstimate to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as ApiFareEstimate;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is ApiFareEstimate&&(identical(other.baseFare, _this.baseFare) || other.baseFare == _this.baseFare)&&(identical(other.distanceFare, _this.distanceFare) || other.distanceFare == _this.distanceFare)&&(identical(other.subtotal, _this.subtotal) || other.subtotal == _this.subtotal)&&(identical(other.platformFee, _this.platformFee) || other.platformFee == _this.platformFee)&&(identical(other.discount, _this.discount) || other.discount == _this.discount)&&(identical(other.total, _this.total) || other.total == _this.total)&&(identical(other.serviceType, _this.serviceType) || other.serviceType == _this.serviceType)&&(identical(other.distanceMeters, _this.distanceMeters) || other.distanceMeters == _this.distanceMeters)&&(identical(other.currency, _this.currency) || other.currency == _this.currency)&&(identical(other.voucherCode, _this.voucherCode) || other.voucherCode == _this.voucherCode));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as ApiFareEstimate;
  return Object.hash(runtimeType,_this.baseFare,_this.distanceFare,_this.subtotal,_this.platformFee,_this.discount,_this.total,_this.serviceType,_this.distanceMeters,_this.currency,_this.voucherCode);
}

@override
String toString() {
  final _this = this as ApiFareEstimate;
  return 'ApiFareEstimate(baseFare: ${_this.baseFare}, distanceFare: ${_this.distanceFare}, subtotal: ${_this.subtotal}, platformFee: ${_this.platformFee}, discount: ${_this.discount}, total: ${_this.total}, serviceType: ${_this.serviceType}, distanceMeters: ${_this.distanceMeters}, currency: ${_this.currency}, voucherCode: ${_this.voucherCode})';
}


}

/// @nodoc
abstract mixin class $ApiFareEstimateCopyWith<$Res>  {
  factory $ApiFareEstimateCopyWith(ApiFareEstimate value, $Res Function(ApiFareEstimate) _then) = _$ApiFareEstimateCopyWithImpl;
@useResult
$Res call({
 int baseFare, int distanceFare, int subtotal, int platformFee, int discount, int total, String serviceType, int distanceMeters, String currency, String? voucherCode
});




}
/// @nodoc
class _$ApiFareEstimateCopyWithImpl<$Res>
    implements $ApiFareEstimateCopyWith<$Res> {
  _$ApiFareEstimateCopyWithImpl(this._self, this._then);

  final ApiFareEstimate _self;
  final $Res Function(ApiFareEstimate) _then;

/// Create a copy of ApiFareEstimate
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? baseFare = null,Object? distanceFare = null,Object? subtotal = null,Object? platformFee = null,Object? discount = null,Object? total = null,Object? serviceType = null,Object? distanceMeters = null,Object? currency = null,Object? voucherCode = freezed,}) {
  return _then(ApiFareEstimate(
baseFare: null == baseFare ? _self.baseFare : baseFare // ignore: cast_nullable_to_non_nullable
as int,distanceFare: null == distanceFare ? _self.distanceFare : distanceFare // ignore: cast_nullable_to_non_nullable
as int,subtotal: null == subtotal ? _self.subtotal : subtotal // ignore: cast_nullable_to_non_nullable
as int,platformFee: null == platformFee ? _self.platformFee : platformFee // ignore: cast_nullable_to_non_nullable
as int,discount: null == discount ? _self.discount : discount // ignore: cast_nullable_to_non_nullable
as int,total: null == total ? _self.total : total // ignore: cast_nullable_to_non_nullable
as int,serviceType: null == serviceType ? _self.serviceType : serviceType // ignore: cast_nullable_to_non_nullable
as String,distanceMeters: null == distanceMeters ? _self.distanceMeters : distanceMeters // ignore: cast_nullable_to_non_nullable
as int,currency: null == currency ? _self.currency : currency // ignore: cast_nullable_to_non_nullable
as String,voucherCode: freezed == voucherCode ? _self.voucherCode : voucherCode // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}

}


/// Adds pattern-matching-related methods to [ApiFareEstimate].
extension ApiFareEstimatePatterns on ApiFareEstimate {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _ApiFareEstimate value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _ApiFareEstimate() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _ApiFareEstimate value)  $default,){
final _that = this;
switch (_that) {
case _ApiFareEstimate():
return $default(_that);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _ApiFareEstimate value)?  $default,){
final _that = this;
switch (_that) {
case _ApiFareEstimate() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( int baseFare,  int distanceFare,  int subtotal,  int platformFee,  int discount,  int total,  String serviceType,  int distanceMeters,  String currency,  String? voucherCode)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _ApiFareEstimate() when $default != null:
return $default(_that.baseFare,_that.distanceFare,_that.subtotal,_that.platformFee,_that.discount,_that.total,_that.serviceType,_that.distanceMeters,_that.currency,_that.voucherCode);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( int baseFare,  int distanceFare,  int subtotal,  int platformFee,  int discount,  int total,  String serviceType,  int distanceMeters,  String currency,  String? voucherCode)  $default,) {final _that = this;
switch (_that) {
case _ApiFareEstimate():
return $default(_that.baseFare,_that.distanceFare,_that.subtotal,_that.platformFee,_that.discount,_that.total,_that.serviceType,_that.distanceMeters,_that.currency,_that.voucherCode);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( int baseFare,  int distanceFare,  int subtotal,  int platformFee,  int discount,  int total,  String serviceType,  int distanceMeters,  String currency,  String? voucherCode)?  $default,) {final _that = this;
switch (_that) {
case _ApiFareEstimate() when $default != null:
return $default(_that.baseFare,_that.distanceFare,_that.subtotal,_that.platformFee,_that.discount,_that.total,_that.serviceType,_that.distanceMeters,_that.currency,_that.voucherCode);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _ApiFareEstimate implements ApiFareEstimate {
  const _ApiFareEstimate({this.baseFare = 0, this.distanceFare = 0, this.subtotal = 0, this.platformFee = 0, this.discount = 0, this.total = 0, this.serviceType = 'ojek', this.distanceMeters = 0, this.currency = 'IDR', this.voucherCode});
  factory _ApiFareEstimate.fromJson(Map<String, dynamic> json) => _$ApiFareEstimateFromJson(json);

@override@JsonKey() final  int baseFare;
@override@JsonKey() final  int distanceFare;
@override@JsonKey() final  int subtotal;
@override@JsonKey() final  int platformFee;
@override@JsonKey() final  int discount;
@override@JsonKey() final  int total;
@override@JsonKey() final  String serviceType;
@override@JsonKey() final  int distanceMeters;
@override@JsonKey() final  String currency;
@override final  String? voucherCode;

/// Create a copy of ApiFareEstimate
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$ApiFareEstimateCopyWith<_ApiFareEstimate> get copyWith => __$ApiFareEstimateCopyWithImpl<_ApiFareEstimate>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$ApiFareEstimateToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _ApiFareEstimate&&(identical(other.baseFare, baseFare) || other.baseFare == baseFare)&&(identical(other.distanceFare, distanceFare) || other.distanceFare == distanceFare)&&(identical(other.subtotal, subtotal) || other.subtotal == subtotal)&&(identical(other.platformFee, platformFee) || other.platformFee == platformFee)&&(identical(other.discount, discount) || other.discount == discount)&&(identical(other.total, total) || other.total == total)&&(identical(other.serviceType, serviceType) || other.serviceType == serviceType)&&(identical(other.distanceMeters, distanceMeters) || other.distanceMeters == distanceMeters)&&(identical(other.currency, currency) || other.currency == currency)&&(identical(other.voucherCode, voucherCode) || other.voucherCode == voucherCode));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,baseFare,distanceFare,subtotal,platformFee,discount,total,serviceType,distanceMeters,currency,voucherCode);
}

@override
String toString() {
    return 'ApiFareEstimate(baseFare: $baseFare, distanceFare: $distanceFare, subtotal: $subtotal, platformFee: $platformFee, discount: $discount, total: $total, serviceType: $serviceType, distanceMeters: $distanceMeters, currency: $currency, voucherCode: $voucherCode)';
}


}

/// @nodoc
abstract mixin class _$ApiFareEstimateCopyWith<$Res> implements $ApiFareEstimateCopyWith<$Res> {
  factory _$ApiFareEstimateCopyWith(_ApiFareEstimate value, $Res Function(_ApiFareEstimate) _then) = __$ApiFareEstimateCopyWithImpl;
@override @useResult
$Res call({
 int baseFare, int distanceFare, int subtotal, int platformFee, int discount, int total, String serviceType, int distanceMeters, String currency, String? voucherCode
});




}
/// @nodoc
class __$ApiFareEstimateCopyWithImpl<$Res>
    implements _$ApiFareEstimateCopyWith<$Res> {
  __$ApiFareEstimateCopyWithImpl(this._self, this._then);

  final _ApiFareEstimate _self;
  final $Res Function(_ApiFareEstimate) _then;

/// Create a copy of ApiFareEstimate
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? baseFare = null,Object? distanceFare = null,Object? subtotal = null,Object? platformFee = null,Object? discount = null,Object? total = null,Object? serviceType = null,Object? distanceMeters = null,Object? currency = null,Object? voucherCode = freezed,}) {
  return _then(_ApiFareEstimate(
baseFare: null == baseFare ? _self.baseFare : baseFare // ignore: cast_nullable_to_non_nullable
as int,distanceFare: null == distanceFare ? _self.distanceFare : distanceFare // ignore: cast_nullable_to_non_nullable
as int,subtotal: null == subtotal ? _self.subtotal : subtotal // ignore: cast_nullable_to_non_nullable
as int,platformFee: null == platformFee ? _self.platformFee : platformFee // ignore: cast_nullable_to_non_nullable
as int,discount: null == discount ? _self.discount : discount // ignore: cast_nullable_to_non_nullable
as int,total: null == total ? _self.total : total // ignore: cast_nullable_to_non_nullable
as int,serviceType: null == serviceType ? _self.serviceType : serviceType // ignore: cast_nullable_to_non_nullable
as String,distanceMeters: null == distanceMeters ? _self.distanceMeters : distanceMeters // ignore: cast_nullable_to_non_nullable
as int,currency: null == currency ? _self.currency : currency // ignore: cast_nullable_to_non_nullable
as String,voucherCode: freezed == voucherCode ? _self.voucherCode : voucherCode // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}


}

// dart format on
