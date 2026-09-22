// This is a generated file - do not edit.
//
// Generated from shopping_sync.proto.

// @dart = 3.3

// ignore_for_file: annotate_overrides, camel_case_types, comment_references
// ignore_for_file: constant_identifier_names
// ignore_for_file: curly_braces_in_flow_control_structures
// ignore_for_file: deprecated_member_use_from_same_package, library_prefixes
// ignore_for_file: non_constant_identifier_names, prefer_relative_imports

import 'dart:core' as $core;

import 'package:fixnum/fixnum.dart' as $fixnum;
import 'package:protobuf/protobuf.dart' as $pb;

import 'shopping_sync.pbenum.dart';

export 'package:protobuf/protobuf.dart' show GeneratedMessageGenericExtensions;

export 'shopping_sync.pbenum.dart';

enum CommandEnvelope_Command {
  createBasket,
  deleteBasket,
  createShop,
  deleteShop,
  addBasketItem,
  removeBasketItem,
  consumeBasketItem,
  notSet
}

/// Commands are immutable and retry-safe. command_id is unique per user and
/// identifies the same operation across retries and application restarts.
class CommandEnvelope extends $pb.GeneratedMessage {
  factory CommandEnvelope({
    $core.String? commandId,
    $core.String? deviceId,
    $fixnum.Int64? clientTimestampMs,
    CreateBasket? createBasket,
    DeleteBasket? deleteBasket,
    CreateShop? createShop,
    DeleteShop? deleteShop,
    AddBasketItem? addBasketItem,
    RemoveBasketItem? removeBasketItem,
    ConsumeBasketItem? consumeBasketItem,
  }) {
    final result = create();
    if (commandId != null) result.commandId = commandId;
    if (deviceId != null) result.deviceId = deviceId;
    if (clientTimestampMs != null) result.clientTimestampMs = clientTimestampMs;
    if (createBasket != null) result.createBasket = createBasket;
    if (deleteBasket != null) result.deleteBasket = deleteBasket;
    if (createShop != null) result.createShop = createShop;
    if (deleteShop != null) result.deleteShop = deleteShop;
    if (addBasketItem != null) result.addBasketItem = addBasketItem;
    if (removeBasketItem != null) result.removeBasketItem = removeBasketItem;
    if (consumeBasketItem != null) result.consumeBasketItem = consumeBasketItem;
    return result;
  }

  CommandEnvelope._();

  factory CommandEnvelope.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory CommandEnvelope.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static const $core.Map<$core.int, CommandEnvelope_Command>
      _CommandEnvelope_CommandByTag = {
    10: CommandEnvelope_Command.createBasket,
    11: CommandEnvelope_Command.deleteBasket,
    12: CommandEnvelope_Command.createShop,
    13: CommandEnvelope_Command.deleteShop,
    14: CommandEnvelope_Command.addBasketItem,
    15: CommandEnvelope_Command.removeBasketItem,
    16: CommandEnvelope_Command.consumeBasketItem,
    0: CommandEnvelope_Command.notSet
  };
  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'CommandEnvelope',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'shopping.sync.v1'),
      createEmptyInstance: create)
    ..oo(0, [10, 11, 12, 13, 14, 15, 16])
    ..aOS(1, _omitFieldNames ? '' : 'commandId')
    ..aOS(2, _omitFieldNames ? '' : 'deviceId')
    ..aInt64(3, _omitFieldNames ? '' : 'clientTimestampMs')
    ..aOM<CreateBasket>(10, _omitFieldNames ? '' : 'createBasket',
        subBuilder: CreateBasket.create)
    ..aOM<DeleteBasket>(11, _omitFieldNames ? '' : 'deleteBasket',
        subBuilder: DeleteBasket.create)
    ..aOM<CreateShop>(12, _omitFieldNames ? '' : 'createShop',
        subBuilder: CreateShop.create)
    ..aOM<DeleteShop>(13, _omitFieldNames ? '' : 'deleteShop',
        subBuilder: DeleteShop.create)
    ..aOM<AddBasketItem>(14, _omitFieldNames ? '' : 'addBasketItem',
        subBuilder: AddBasketItem.create)
    ..aOM<RemoveBasketItem>(15, _omitFieldNames ? '' : 'removeBasketItem',
        subBuilder: RemoveBasketItem.create)
    ..aOM<ConsumeBasketItem>(16, _omitFieldNames ? '' : 'consumeBasketItem',
        subBuilder: ConsumeBasketItem.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CommandEnvelope clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CommandEnvelope copyWith(void Function(CommandEnvelope) updates) =>
      super.copyWith((message) => updates(message as CommandEnvelope))
          as CommandEnvelope;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static CommandEnvelope create() => CommandEnvelope._();
  @$core.override
  CommandEnvelope createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static CommandEnvelope getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<CommandEnvelope>(create);
  static CommandEnvelope? _defaultInstance;

  @$pb.TagNumber(10)
  @$pb.TagNumber(11)
  @$pb.TagNumber(12)
  @$pb.TagNumber(13)
  @$pb.TagNumber(14)
  @$pb.TagNumber(15)
  @$pb.TagNumber(16)
  CommandEnvelope_Command whichCommand() =>
      _CommandEnvelope_CommandByTag[$_whichOneof(0)]!;
  @$pb.TagNumber(10)
  @$pb.TagNumber(11)
  @$pb.TagNumber(12)
  @$pb.TagNumber(13)
  @$pb.TagNumber(14)
  @$pb.TagNumber(15)
  @$pb.TagNumber(16)
  void clearCommand() => $_clearField($_whichOneof(0));

  @$pb.TagNumber(1)
  $core.String get commandId => $_getSZ(0);
  @$pb.TagNumber(1)
  set commandId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasCommandId() => $_has(0);
  @$pb.TagNumber(1)
  void clearCommandId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get deviceId => $_getSZ(1);
  @$pb.TagNumber(2)
  set deviceId($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasDeviceId() => $_has(1);
  @$pb.TagNumber(2)
  void clearDeviceId() => $_clearField(2);

  @$pb.TagNumber(3)
  $fixnum.Int64 get clientTimestampMs => $_getI64(2);
  @$pb.TagNumber(3)
  set clientTimestampMs($fixnum.Int64 value) => $_setInt64(2, value);
  @$pb.TagNumber(3)
  $core.bool hasClientTimestampMs() => $_has(2);
  @$pb.TagNumber(3)
  void clearClientTimestampMs() => $_clearField(3);

  @$pb.TagNumber(10)
  CreateBasket get createBasket => $_getN(3);
  @$pb.TagNumber(10)
  set createBasket(CreateBasket value) => $_setField(10, value);
  @$pb.TagNumber(10)
  $core.bool hasCreateBasket() => $_has(3);
  @$pb.TagNumber(10)
  void clearCreateBasket() => $_clearField(10);
  @$pb.TagNumber(10)
  CreateBasket ensureCreateBasket() => $_ensure(3);

  @$pb.TagNumber(11)
  DeleteBasket get deleteBasket => $_getN(4);
  @$pb.TagNumber(11)
  set deleteBasket(DeleteBasket value) => $_setField(11, value);
  @$pb.TagNumber(11)
  $core.bool hasDeleteBasket() => $_has(4);
  @$pb.TagNumber(11)
  void clearDeleteBasket() => $_clearField(11);
  @$pb.TagNumber(11)
  DeleteBasket ensureDeleteBasket() => $_ensure(4);

  @$pb.TagNumber(12)
  CreateShop get createShop => $_getN(5);
  @$pb.TagNumber(12)
  set createShop(CreateShop value) => $_setField(12, value);
  @$pb.TagNumber(12)
  $core.bool hasCreateShop() => $_has(5);
  @$pb.TagNumber(12)
  void clearCreateShop() => $_clearField(12);
  @$pb.TagNumber(12)
  CreateShop ensureCreateShop() => $_ensure(5);

  @$pb.TagNumber(13)
  DeleteShop get deleteShop => $_getN(6);
  @$pb.TagNumber(13)
  set deleteShop(DeleteShop value) => $_setField(13, value);
  @$pb.TagNumber(13)
  $core.bool hasDeleteShop() => $_has(6);
  @$pb.TagNumber(13)
  void clearDeleteShop() => $_clearField(13);
  @$pb.TagNumber(13)
  DeleteShop ensureDeleteShop() => $_ensure(6);

  @$pb.TagNumber(14)
  AddBasketItem get addBasketItem => $_getN(7);
  @$pb.TagNumber(14)
  set addBasketItem(AddBasketItem value) => $_setField(14, value);
  @$pb.TagNumber(14)
  $core.bool hasAddBasketItem() => $_has(7);
  @$pb.TagNumber(14)
  void clearAddBasketItem() => $_clearField(14);
  @$pb.TagNumber(14)
  AddBasketItem ensureAddBasketItem() => $_ensure(7);

  @$pb.TagNumber(15)
  RemoveBasketItem get removeBasketItem => $_getN(8);
  @$pb.TagNumber(15)
  set removeBasketItem(RemoveBasketItem value) => $_setField(15, value);
  @$pb.TagNumber(15)
  $core.bool hasRemoveBasketItem() => $_has(8);
  @$pb.TagNumber(15)
  void clearRemoveBasketItem() => $_clearField(15);
  @$pb.TagNumber(15)
  RemoveBasketItem ensureRemoveBasketItem() => $_ensure(8);

  @$pb.TagNumber(16)
  ConsumeBasketItem get consumeBasketItem => $_getN(9);
  @$pb.TagNumber(16)
  set consumeBasketItem(ConsumeBasketItem value) => $_setField(16, value);
  @$pb.TagNumber(16)
  $core.bool hasConsumeBasketItem() => $_has(9);
  @$pb.TagNumber(16)
  void clearConsumeBasketItem() => $_clearField(16);
  @$pb.TagNumber(16)
  ConsumeBasketItem ensureConsumeBasketItem() => $_ensure(9);
}

class CreateBasket extends $pb.GeneratedMessage {
  factory CreateBasket({
    $core.String? basketId,
    $core.String? name,
  }) {
    final result = create();
    if (basketId != null) result.basketId = basketId;
    if (name != null) result.name = name;
    return result;
  }

  CreateBasket._();

  factory CreateBasket.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory CreateBasket.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'CreateBasket',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'shopping.sync.v1'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'basketId')
    ..aOS(2, _omitFieldNames ? '' : 'name')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CreateBasket clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CreateBasket copyWith(void Function(CreateBasket) updates) =>
      super.copyWith((message) => updates(message as CreateBasket))
          as CreateBasket;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static CreateBasket create() => CreateBasket._();
  @$core.override
  CreateBasket createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static CreateBasket getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<CreateBasket>(create);
  static CreateBasket? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get basketId => $_getSZ(0);
  @$pb.TagNumber(1)
  set basketId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasBasketId() => $_has(0);
  @$pb.TagNumber(1)
  void clearBasketId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get name => $_getSZ(1);
  @$pb.TagNumber(2)
  set name($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasName() => $_has(1);
  @$pb.TagNumber(2)
  void clearName() => $_clearField(2);
}

class DeleteBasket extends $pb.GeneratedMessage {
  factory DeleteBasket({
    $core.String? basketId,
    $fixnum.Int64? expectedVersion,
  }) {
    final result = create();
    if (basketId != null) result.basketId = basketId;
    if (expectedVersion != null) result.expectedVersion = expectedVersion;
    return result;
  }

  DeleteBasket._();

  factory DeleteBasket.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory DeleteBasket.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'DeleteBasket',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'shopping.sync.v1'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'basketId')
    ..aInt64(2, _omitFieldNames ? '' : 'expectedVersion')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DeleteBasket clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DeleteBasket copyWith(void Function(DeleteBasket) updates) =>
      super.copyWith((message) => updates(message as DeleteBasket))
          as DeleteBasket;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static DeleteBasket create() => DeleteBasket._();
  @$core.override
  DeleteBasket createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static DeleteBasket getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<DeleteBasket>(create);
  static DeleteBasket? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get basketId => $_getSZ(0);
  @$pb.TagNumber(1)
  set basketId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasBasketId() => $_has(0);
  @$pb.TagNumber(1)
  void clearBasketId() => $_clearField(1);

  @$pb.TagNumber(2)
  $fixnum.Int64 get expectedVersion => $_getI64(1);
  @$pb.TagNumber(2)
  set expectedVersion($fixnum.Int64 value) => $_setInt64(1, value);
  @$pb.TagNumber(2)
  $core.bool hasExpectedVersion() => $_has(1);
  @$pb.TagNumber(2)
  void clearExpectedVersion() => $_clearField(2);
}

class CreateShop extends $pb.GeneratedMessage {
  factory CreateShop({
    $core.String? shopId,
    $core.String? name,
  }) {
    final result = create();
    if (shopId != null) result.shopId = shopId;
    if (name != null) result.name = name;
    return result;
  }

  CreateShop._();

  factory CreateShop.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory CreateShop.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'CreateShop',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'shopping.sync.v1'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'shopId')
    ..aOS(2, _omitFieldNames ? '' : 'name')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CreateShop clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CreateShop copyWith(void Function(CreateShop) updates) =>
      super.copyWith((message) => updates(message as CreateShop)) as CreateShop;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static CreateShop create() => CreateShop._();
  @$core.override
  CreateShop createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static CreateShop getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<CreateShop>(create);
  static CreateShop? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get shopId => $_getSZ(0);
  @$pb.TagNumber(1)
  set shopId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasShopId() => $_has(0);
  @$pb.TagNumber(1)
  void clearShopId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get name => $_getSZ(1);
  @$pb.TagNumber(2)
  set name($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasName() => $_has(1);
  @$pb.TagNumber(2)
  void clearName() => $_clearField(2);
}

class DeleteShop extends $pb.GeneratedMessage {
  factory DeleteShop({
    $core.String? shopId,
    $fixnum.Int64? expectedVersion,
  }) {
    final result = create();
    if (shopId != null) result.shopId = shopId;
    if (expectedVersion != null) result.expectedVersion = expectedVersion;
    return result;
  }

  DeleteShop._();

  factory DeleteShop.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory DeleteShop.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'DeleteShop',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'shopping.sync.v1'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'shopId')
    ..aInt64(2, _omitFieldNames ? '' : 'expectedVersion')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DeleteShop clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DeleteShop copyWith(void Function(DeleteShop) updates) =>
      super.copyWith((message) => updates(message as DeleteShop)) as DeleteShop;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static DeleteShop create() => DeleteShop._();
  @$core.override
  DeleteShop createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static DeleteShop getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<DeleteShop>(create);
  static DeleteShop? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get shopId => $_getSZ(0);
  @$pb.TagNumber(1)
  set shopId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasShopId() => $_has(0);
  @$pb.TagNumber(1)
  void clearShopId() => $_clearField(1);

  @$pb.TagNumber(2)
  $fixnum.Int64 get expectedVersion => $_getI64(1);
  @$pb.TagNumber(2)
  set expectedVersion($fixnum.Int64 value) => $_setInt64(1, value);
  @$pb.TagNumber(2)
  $core.bool hasExpectedVersion() => $_has(1);
  @$pb.TagNumber(2)
  void clearExpectedVersion() => $_clearField(2);
}

/// basket_item_id is generated before the local transaction. It is independent
/// from the server's canonical catalog item identity.
class AddBasketItem extends $pb.GeneratedMessage {
  factory AddBasketItem({
    $core.String? basketId,
    $core.String? basketItemId,
    $core.String? itemName,
    $fixnum.Int64? expectedBasketVersion,
  }) {
    final result = create();
    if (basketId != null) result.basketId = basketId;
    if (basketItemId != null) result.basketItemId = basketItemId;
    if (itemName != null) result.itemName = itemName;
    if (expectedBasketVersion != null)
      result.expectedBasketVersion = expectedBasketVersion;
    return result;
  }

  AddBasketItem._();

  factory AddBasketItem.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory AddBasketItem.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'AddBasketItem',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'shopping.sync.v1'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'basketId')
    ..aOS(2, _omitFieldNames ? '' : 'basketItemId')
    ..aOS(3, _omitFieldNames ? '' : 'itemName')
    ..aInt64(4, _omitFieldNames ? '' : 'expectedBasketVersion')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  AddBasketItem clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  AddBasketItem copyWith(void Function(AddBasketItem) updates) =>
      super.copyWith((message) => updates(message as AddBasketItem))
          as AddBasketItem;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static AddBasketItem create() => AddBasketItem._();
  @$core.override
  AddBasketItem createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static AddBasketItem getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<AddBasketItem>(create);
  static AddBasketItem? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get basketId => $_getSZ(0);
  @$pb.TagNumber(1)
  set basketId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasBasketId() => $_has(0);
  @$pb.TagNumber(1)
  void clearBasketId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get basketItemId => $_getSZ(1);
  @$pb.TagNumber(2)
  set basketItemId($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasBasketItemId() => $_has(1);
  @$pb.TagNumber(2)
  void clearBasketItemId() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.String get itemName => $_getSZ(2);
  @$pb.TagNumber(3)
  set itemName($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasItemName() => $_has(2);
  @$pb.TagNumber(3)
  void clearItemName() => $_clearField(3);

  @$pb.TagNumber(4)
  $fixnum.Int64 get expectedBasketVersion => $_getI64(3);
  @$pb.TagNumber(4)
  set expectedBasketVersion($fixnum.Int64 value) => $_setInt64(3, value);
  @$pb.TagNumber(4)
  $core.bool hasExpectedBasketVersion() => $_has(3);
  @$pb.TagNumber(4)
  void clearExpectedBasketVersion() => $_clearField(4);
}

class RemoveBasketItem extends $pb.GeneratedMessage {
  factory RemoveBasketItem({
    $core.String? basketId,
    $core.String? basketItemId,
    $fixnum.Int64? expectedBasketVersion,
  }) {
    final result = create();
    if (basketId != null) result.basketId = basketId;
    if (basketItemId != null) result.basketItemId = basketItemId;
    if (expectedBasketVersion != null)
      result.expectedBasketVersion = expectedBasketVersion;
    return result;
  }

  RemoveBasketItem._();

  factory RemoveBasketItem.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory RemoveBasketItem.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'RemoveBasketItem',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'shopping.sync.v1'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'basketId')
    ..aOS(2, _omitFieldNames ? '' : 'basketItemId')
    ..aInt64(3, _omitFieldNames ? '' : 'expectedBasketVersion')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RemoveBasketItem clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RemoveBasketItem copyWith(void Function(RemoveBasketItem) updates) =>
      super.copyWith((message) => updates(message as RemoveBasketItem))
          as RemoveBasketItem;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static RemoveBasketItem create() => RemoveBasketItem._();
  @$core.override
  RemoveBasketItem createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static RemoveBasketItem getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<RemoveBasketItem>(create);
  static RemoveBasketItem? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get basketId => $_getSZ(0);
  @$pb.TagNumber(1)
  set basketId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasBasketId() => $_has(0);
  @$pb.TagNumber(1)
  void clearBasketId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get basketItemId => $_getSZ(1);
  @$pb.TagNumber(2)
  set basketItemId($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasBasketItemId() => $_has(1);
  @$pb.TagNumber(2)
  void clearBasketItemId() => $_clearField(2);

  @$pb.TagNumber(3)
  $fixnum.Int64 get expectedBasketVersion => $_getI64(2);
  @$pb.TagNumber(3)
  set expectedBasketVersion($fixnum.Int64 value) => $_setInt64(2, value);
  @$pb.TagNumber(3)
  $core.bool hasExpectedBasketVersion() => $_has(2);
  @$pb.TagNumber(3)
  void clearExpectedBasketVersion() => $_clearField(3);
}

class ConsumeBasketItem extends $pb.GeneratedMessage {
  factory ConsumeBasketItem({
    $core.String? basketId,
    $core.String? basketItemId,
    $core.String? shopId,
    $fixnum.Int64? expectedBasketVersion,
  }) {
    final result = create();
    if (basketId != null) result.basketId = basketId;
    if (basketItemId != null) result.basketItemId = basketItemId;
    if (shopId != null) result.shopId = shopId;
    if (expectedBasketVersion != null)
      result.expectedBasketVersion = expectedBasketVersion;
    return result;
  }

  ConsumeBasketItem._();

  factory ConsumeBasketItem.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory ConsumeBasketItem.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ConsumeBasketItem',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'shopping.sync.v1'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'basketId')
    ..aOS(2, _omitFieldNames ? '' : 'basketItemId')
    ..aOS(3, _omitFieldNames ? '' : 'shopId')
    ..aInt64(4, _omitFieldNames ? '' : 'expectedBasketVersion')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ConsumeBasketItem clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ConsumeBasketItem copyWith(void Function(ConsumeBasketItem) updates) =>
      super.copyWith((message) => updates(message as ConsumeBasketItem))
          as ConsumeBasketItem;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static ConsumeBasketItem create() => ConsumeBasketItem._();
  @$core.override
  ConsumeBasketItem createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static ConsumeBasketItem getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ConsumeBasketItem>(create);
  static ConsumeBasketItem? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get basketId => $_getSZ(0);
  @$pb.TagNumber(1)
  set basketId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasBasketId() => $_has(0);
  @$pb.TagNumber(1)
  void clearBasketId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get basketItemId => $_getSZ(1);
  @$pb.TagNumber(2)
  set basketItemId($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasBasketItemId() => $_has(1);
  @$pb.TagNumber(2)
  void clearBasketItemId() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.String get shopId => $_getSZ(2);
  @$pb.TagNumber(3)
  set shopId($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasShopId() => $_has(2);
  @$pb.TagNumber(3)
  void clearShopId() => $_clearField(3);

  @$pb.TagNumber(4)
  $fixnum.Int64 get expectedBasketVersion => $_getI64(3);
  @$pb.TagNumber(4)
  set expectedBasketVersion($fixnum.Int64 value) => $_setInt64(3, value);
  @$pb.TagNumber(4)
  $core.bool hasExpectedBasketVersion() => $_has(3);
  @$pb.TagNumber(4)
  void clearExpectedBasketVersion() => $_clearField(4);
}

class CommandResult extends $pb.GeneratedMessage {
  factory CommandResult({
    $core.String? commandId,
    CommandStatus? status,
    $core.String? rejectionCode,
    $core.String? rejectionMessage,
  }) {
    final result = create();
    if (commandId != null) result.commandId = commandId;
    if (status != null) result.status = status;
    if (rejectionCode != null) result.rejectionCode = rejectionCode;
    if (rejectionMessage != null) result.rejectionMessage = rejectionMessage;
    return result;
  }

  CommandResult._();

  factory CommandResult.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory CommandResult.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'CommandResult',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'shopping.sync.v1'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'commandId')
    ..aE<CommandStatus>(2, _omitFieldNames ? '' : 'status',
        enumValues: CommandStatus.values)
    ..aOS(3, _omitFieldNames ? '' : 'rejectionCode')
    ..aOS(4, _omitFieldNames ? '' : 'rejectionMessage')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CommandResult clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CommandResult copyWith(void Function(CommandResult) updates) =>
      super.copyWith((message) => updates(message as CommandResult))
          as CommandResult;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static CommandResult create() => CommandResult._();
  @$core.override
  CommandResult createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static CommandResult getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<CommandResult>(create);
  static CommandResult? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get commandId => $_getSZ(0);
  @$pb.TagNumber(1)
  set commandId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasCommandId() => $_has(0);
  @$pb.TagNumber(1)
  void clearCommandId() => $_clearField(1);

  @$pb.TagNumber(2)
  CommandStatus get status => $_getN(1);
  @$pb.TagNumber(2)
  set status(CommandStatus value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasStatus() => $_has(1);
  @$pb.TagNumber(2)
  void clearStatus() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.String get rejectionCode => $_getSZ(2);
  @$pb.TagNumber(3)
  set rejectionCode($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasRejectionCode() => $_has(2);
  @$pb.TagNumber(3)
  void clearRejectionCode() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.String get rejectionMessage => $_getSZ(3);
  @$pb.TagNumber(4)
  set rejectionMessage($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasRejectionMessage() => $_has(3);
  @$pb.TagNumber(4)
  void clearRejectionMessage() => $_clearField(4);
}

class PushCommandsRequest extends $pb.GeneratedMessage {
  factory PushCommandsRequest({
    $core.Iterable<CommandEnvelope>? commands,
  }) {
    final result = create();
    if (commands != null) result.commands.addAll(commands);
    return result;
  }

  PushCommandsRequest._();

  factory PushCommandsRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory PushCommandsRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'PushCommandsRequest',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'shopping.sync.v1'),
      createEmptyInstance: create)
    ..pPM<CommandEnvelope>(1, _omitFieldNames ? '' : 'commands',
        subBuilder: CommandEnvelope.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PushCommandsRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PushCommandsRequest copyWith(void Function(PushCommandsRequest) updates) =>
      super.copyWith((message) => updates(message as PushCommandsRequest))
          as PushCommandsRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static PushCommandsRequest create() => PushCommandsRequest._();
  @$core.override
  PushCommandsRequest createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static PushCommandsRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<PushCommandsRequest>(create);
  static PushCommandsRequest? _defaultInstance;

  @$pb.TagNumber(1)
  $pb.PbList<CommandEnvelope> get commands => $_getList(0);
}

class PushCommandsResponse extends $pb.GeneratedMessage {
  factory PushCommandsResponse({
    $core.Iterable<CommandResult>? results,
  }) {
    final result = create();
    if (results != null) result.results.addAll(results);
    return result;
  }

  PushCommandsResponse._();

  factory PushCommandsResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory PushCommandsResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'PushCommandsResponse',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'shopping.sync.v1'),
      createEmptyInstance: create)
    ..pPM<CommandResult>(1, _omitFieldNames ? '' : 'results',
        subBuilder: CommandResult.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PushCommandsResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PushCommandsResponse copyWith(void Function(PushCommandsResponse) updates) =>
      super.copyWith((message) => updates(message as PushCommandsResponse))
          as PushCommandsResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static PushCommandsResponse create() => PushCommandsResponse._();
  @$core.override
  PushCommandsResponse createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static PushCommandsResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<PushCommandsResponse>(create);
  static PushCommandsResponse? _defaultInstance;

  @$pb.TagNumber(1)
  $pb.PbList<CommandResult> get results => $_getList(0);
}

class PullChangesRequest extends $pb.GeneratedMessage {
  factory PullChangesRequest({
    $fixnum.Int64? afterCursor,
    $core.int? limit,
  }) {
    final result = create();
    if (afterCursor != null) result.afterCursor = afterCursor;
    if (limit != null) result.limit = limit;
    return result;
  }

  PullChangesRequest._();

  factory PullChangesRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory PullChangesRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'PullChangesRequest',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'shopping.sync.v1'),
      createEmptyInstance: create)
    ..aInt64(1, _omitFieldNames ? '' : 'afterCursor')
    ..aI(2, _omitFieldNames ? '' : 'limit', fieldType: $pb.PbFieldType.OU3)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PullChangesRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PullChangesRequest copyWith(void Function(PullChangesRequest) updates) =>
      super.copyWith((message) => updates(message as PullChangesRequest))
          as PullChangesRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static PullChangesRequest create() => PullChangesRequest._();
  @$core.override
  PullChangesRequest createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static PullChangesRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<PullChangesRequest>(create);
  static PullChangesRequest? _defaultInstance;

  @$pb.TagNumber(1)
  $fixnum.Int64 get afterCursor => $_getI64(0);
  @$pb.TagNumber(1)
  set afterCursor($fixnum.Int64 value) => $_setInt64(0, value);
  @$pb.TagNumber(1)
  $core.bool hasAfterCursor() => $_has(0);
  @$pb.TagNumber(1)
  void clearAfterCursor() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.int get limit => $_getIZ(1);
  @$pb.TagNumber(2)
  set limit($core.int value) => $_setUnsignedInt32(1, value);
  @$pb.TagNumber(2)
  $core.bool hasLimit() => $_has(1);
  @$pb.TagNumber(2)
  void clearLimit() => $_clearField(2);
}

class PullChangesResponse extends $pb.GeneratedMessage {
  factory PullChangesResponse({
    $core.Iterable<ChangeEnvelope>? changes,
    $fixnum.Int64? nextCursor,
    $core.bool? hasMore,
  }) {
    final result = create();
    if (changes != null) result.changes.addAll(changes);
    if (nextCursor != null) result.nextCursor = nextCursor;
    if (hasMore != null) result.hasMore = hasMore;
    return result;
  }

  PullChangesResponse._();

  factory PullChangesResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory PullChangesResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'PullChangesResponse',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'shopping.sync.v1'),
      createEmptyInstance: create)
    ..pPM<ChangeEnvelope>(1, _omitFieldNames ? '' : 'changes',
        subBuilder: ChangeEnvelope.create)
    ..aInt64(2, _omitFieldNames ? '' : 'nextCursor')
    ..aOB(3, _omitFieldNames ? '' : 'hasMore')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PullChangesResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PullChangesResponse copyWith(void Function(PullChangesResponse) updates) =>
      super.copyWith((message) => updates(message as PullChangesResponse))
          as PullChangesResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static PullChangesResponse create() => PullChangesResponse._();
  @$core.override
  PullChangesResponse createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static PullChangesResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<PullChangesResponse>(create);
  static PullChangesResponse? _defaultInstance;

  @$pb.TagNumber(1)
  $pb.PbList<ChangeEnvelope> get changes => $_getList(0);

  @$pb.TagNumber(2)
  $fixnum.Int64 get nextCursor => $_getI64(1);
  @$pb.TagNumber(2)
  set nextCursor($fixnum.Int64 value) => $_setInt64(1, value);
  @$pb.TagNumber(2)
  $core.bool hasNextCursor() => $_has(1);
  @$pb.TagNumber(2)
  void clearNextCursor() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.bool get hasMore => $_getBF(2);
  @$pb.TagNumber(3)
  set hasMore($core.bool value) => $_setBool(2, value);
  @$pb.TagNumber(3)
  $core.bool hasHasMore() => $_has(2);
  @$pb.TagNumber(3)
  void clearHasMore() => $_clearField(3);
}

enum ChangeEnvelope_Change { basket, shop, notSet }

class ChangeEnvelope extends $pb.GeneratedMessage {
  factory ChangeEnvelope({
    $fixnum.Int64? cursor,
    $core.String? commandId,
    BasketChange? basket,
    ShopChange? shop,
  }) {
    final result = create();
    if (cursor != null) result.cursor = cursor;
    if (commandId != null) result.commandId = commandId;
    if (basket != null) result.basket = basket;
    if (shop != null) result.shop = shop;
    return result;
  }

  ChangeEnvelope._();

  factory ChangeEnvelope.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory ChangeEnvelope.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static const $core.Map<$core.int, ChangeEnvelope_Change>
      _ChangeEnvelope_ChangeByTag = {
    10: ChangeEnvelope_Change.basket,
    11: ChangeEnvelope_Change.shop,
    0: ChangeEnvelope_Change.notSet
  };
  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ChangeEnvelope',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'shopping.sync.v1'),
      createEmptyInstance: create)
    ..oo(0, [10, 11])
    ..aInt64(1, _omitFieldNames ? '' : 'cursor')
    ..aOS(2, _omitFieldNames ? '' : 'commandId')
    ..aOM<BasketChange>(10, _omitFieldNames ? '' : 'basket',
        subBuilder: BasketChange.create)
    ..aOM<ShopChange>(11, _omitFieldNames ? '' : 'shop',
        subBuilder: ShopChange.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ChangeEnvelope clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ChangeEnvelope copyWith(void Function(ChangeEnvelope) updates) =>
      super.copyWith((message) => updates(message as ChangeEnvelope))
          as ChangeEnvelope;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static ChangeEnvelope create() => ChangeEnvelope._();
  @$core.override
  ChangeEnvelope createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static ChangeEnvelope getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ChangeEnvelope>(create);
  static ChangeEnvelope? _defaultInstance;

  @$pb.TagNumber(10)
  @$pb.TagNumber(11)
  ChangeEnvelope_Change whichChange() =>
      _ChangeEnvelope_ChangeByTag[$_whichOneof(0)]!;
  @$pb.TagNumber(10)
  @$pb.TagNumber(11)
  void clearChange() => $_clearField($_whichOneof(0));

  @$pb.TagNumber(1)
  $fixnum.Int64 get cursor => $_getI64(0);
  @$pb.TagNumber(1)
  set cursor($fixnum.Int64 value) => $_setInt64(0, value);
  @$pb.TagNumber(1)
  $core.bool hasCursor() => $_has(0);
  @$pb.TagNumber(1)
  void clearCursor() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get commandId => $_getSZ(1);
  @$pb.TagNumber(2)
  set commandId($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasCommandId() => $_has(1);
  @$pb.TagNumber(2)
  void clearCommandId() => $_clearField(2);

  @$pb.TagNumber(10)
  BasketChange get basket => $_getN(2);
  @$pb.TagNumber(10)
  set basket(BasketChange value) => $_setField(10, value);
  @$pb.TagNumber(10)
  $core.bool hasBasket() => $_has(2);
  @$pb.TagNumber(10)
  void clearBasket() => $_clearField(10);
  @$pb.TagNumber(10)
  BasketChange ensureBasket() => $_ensure(2);

  @$pb.TagNumber(11)
  ShopChange get shop => $_getN(3);
  @$pb.TagNumber(11)
  set shop(ShopChange value) => $_setField(11, value);
  @$pb.TagNumber(11)
  $core.bool hasShop() => $_has(3);
  @$pb.TagNumber(11)
  void clearShop() => $_clearField(11);
  @$pb.TagNumber(11)
  ShopChange ensureShop() => $_ensure(3);
}

class BasketChange extends $pb.GeneratedMessage {
  factory BasketChange({
    ChangeOperation? operation,
    BasketSnapshot? snapshot,
    $core.String? basketId,
    $fixnum.Int64? version,
  }) {
    final result = create();
    if (operation != null) result.operation = operation;
    if (snapshot != null) result.snapshot = snapshot;
    if (basketId != null) result.basketId = basketId;
    if (version != null) result.version = version;
    return result;
  }

  BasketChange._();

  factory BasketChange.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory BasketChange.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'BasketChange',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'shopping.sync.v1'),
      createEmptyInstance: create)
    ..aE<ChangeOperation>(1, _omitFieldNames ? '' : 'operation',
        enumValues: ChangeOperation.values)
    ..aOM<BasketSnapshot>(2, _omitFieldNames ? '' : 'snapshot',
        subBuilder: BasketSnapshot.create)
    ..aOS(3, _omitFieldNames ? '' : 'basketId')
    ..aInt64(4, _omitFieldNames ? '' : 'version')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  BasketChange clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  BasketChange copyWith(void Function(BasketChange) updates) =>
      super.copyWith((message) => updates(message as BasketChange))
          as BasketChange;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static BasketChange create() => BasketChange._();
  @$core.override
  BasketChange createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static BasketChange getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<BasketChange>(create);
  static BasketChange? _defaultInstance;

  @$pb.TagNumber(1)
  ChangeOperation get operation => $_getN(0);
  @$pb.TagNumber(1)
  set operation(ChangeOperation value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasOperation() => $_has(0);
  @$pb.TagNumber(1)
  void clearOperation() => $_clearField(1);

  @$pb.TagNumber(2)
  BasketSnapshot get snapshot => $_getN(1);
  @$pb.TagNumber(2)
  set snapshot(BasketSnapshot value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasSnapshot() => $_has(1);
  @$pb.TagNumber(2)
  void clearSnapshot() => $_clearField(2);
  @$pb.TagNumber(2)
  BasketSnapshot ensureSnapshot() => $_ensure(1);

  @$pb.TagNumber(3)
  $core.String get basketId => $_getSZ(2);
  @$pb.TagNumber(3)
  set basketId($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasBasketId() => $_has(2);
  @$pb.TagNumber(3)
  void clearBasketId() => $_clearField(3);

  @$pb.TagNumber(4)
  $fixnum.Int64 get version => $_getI64(3);
  @$pb.TagNumber(4)
  set version($fixnum.Int64 value) => $_setInt64(3, value);
  @$pb.TagNumber(4)
  $core.bool hasVersion() => $_has(3);
  @$pb.TagNumber(4)
  void clearVersion() => $_clearField(4);
}

class ShopChange extends $pb.GeneratedMessage {
  factory ShopChange({
    ChangeOperation? operation,
    ShopSnapshot? snapshot,
    $core.String? shopId,
    $fixnum.Int64? version,
  }) {
    final result = create();
    if (operation != null) result.operation = operation;
    if (snapshot != null) result.snapshot = snapshot;
    if (shopId != null) result.shopId = shopId;
    if (version != null) result.version = version;
    return result;
  }

  ShopChange._();

  factory ShopChange.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory ShopChange.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ShopChange',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'shopping.sync.v1'),
      createEmptyInstance: create)
    ..aE<ChangeOperation>(1, _omitFieldNames ? '' : 'operation',
        enumValues: ChangeOperation.values)
    ..aOM<ShopSnapshot>(2, _omitFieldNames ? '' : 'snapshot',
        subBuilder: ShopSnapshot.create)
    ..aOS(3, _omitFieldNames ? '' : 'shopId')
    ..aInt64(4, _omitFieldNames ? '' : 'version')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ShopChange clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ShopChange copyWith(void Function(ShopChange) updates) =>
      super.copyWith((message) => updates(message as ShopChange)) as ShopChange;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static ShopChange create() => ShopChange._();
  @$core.override
  ShopChange createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static ShopChange getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ShopChange>(create);
  static ShopChange? _defaultInstance;

  @$pb.TagNumber(1)
  ChangeOperation get operation => $_getN(0);
  @$pb.TagNumber(1)
  set operation(ChangeOperation value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasOperation() => $_has(0);
  @$pb.TagNumber(1)
  void clearOperation() => $_clearField(1);

  @$pb.TagNumber(2)
  ShopSnapshot get snapshot => $_getN(1);
  @$pb.TagNumber(2)
  set snapshot(ShopSnapshot value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasSnapshot() => $_has(1);
  @$pb.TagNumber(2)
  void clearSnapshot() => $_clearField(2);
  @$pb.TagNumber(2)
  ShopSnapshot ensureSnapshot() => $_ensure(1);

  @$pb.TagNumber(3)
  $core.String get shopId => $_getSZ(2);
  @$pb.TagNumber(3)
  set shopId($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasShopId() => $_has(2);
  @$pb.TagNumber(3)
  void clearShopId() => $_clearField(3);

  @$pb.TagNumber(4)
  $fixnum.Int64 get version => $_getI64(3);
  @$pb.TagNumber(4)
  set version($fixnum.Int64 value) => $_setInt64(3, value);
  @$pb.TagNumber(4)
  $core.bool hasVersion() => $_has(3);
  @$pb.TagNumber(4)
  void clearVersion() => $_clearField(4);
}

class BasketSnapshot extends $pb.GeneratedMessage {
  factory BasketSnapshot({
    $core.String? id,
    $core.String? name,
    $fixnum.Int64? version,
    $core.Iterable<BasketItemSnapshot>? items,
  }) {
    final result = create();
    if (id != null) result.id = id;
    if (name != null) result.name = name;
    if (version != null) result.version = version;
    if (items != null) result.items.addAll(items);
    return result;
  }

  BasketSnapshot._();

  factory BasketSnapshot.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory BasketSnapshot.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'BasketSnapshot',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'shopping.sync.v1'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'id')
    ..aOS(2, _omitFieldNames ? '' : 'name')
    ..aInt64(3, _omitFieldNames ? '' : 'version')
    ..pPM<BasketItemSnapshot>(4, _omitFieldNames ? '' : 'items',
        subBuilder: BasketItemSnapshot.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  BasketSnapshot clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  BasketSnapshot copyWith(void Function(BasketSnapshot) updates) =>
      super.copyWith((message) => updates(message as BasketSnapshot))
          as BasketSnapshot;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static BasketSnapshot create() => BasketSnapshot._();
  @$core.override
  BasketSnapshot createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static BasketSnapshot getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<BasketSnapshot>(create);
  static BasketSnapshot? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get id => $_getSZ(0);
  @$pb.TagNumber(1)
  set id($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasId() => $_has(0);
  @$pb.TagNumber(1)
  void clearId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get name => $_getSZ(1);
  @$pb.TagNumber(2)
  set name($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasName() => $_has(1);
  @$pb.TagNumber(2)
  void clearName() => $_clearField(2);

  @$pb.TagNumber(3)
  $fixnum.Int64 get version => $_getI64(2);
  @$pb.TagNumber(3)
  set version($fixnum.Int64 value) => $_setInt64(2, value);
  @$pb.TagNumber(3)
  $core.bool hasVersion() => $_has(2);
  @$pb.TagNumber(3)
  void clearVersion() => $_clearField(3);

  @$pb.TagNumber(4)
  $pb.PbList<BasketItemSnapshot> get items => $_getList(3);
}

class BasketItemSnapshot extends $pb.GeneratedMessage {
  factory BasketItemSnapshot({
    $core.String? id,
    $core.String? canonicalItemId,
    $core.String? name,
  }) {
    final result = create();
    if (id != null) result.id = id;
    if (canonicalItemId != null) result.canonicalItemId = canonicalItemId;
    if (name != null) result.name = name;
    return result;
  }

  BasketItemSnapshot._();

  factory BasketItemSnapshot.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory BasketItemSnapshot.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'BasketItemSnapshot',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'shopping.sync.v1'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'id')
    ..aOS(2, _omitFieldNames ? '' : 'canonicalItemId')
    ..aOS(3, _omitFieldNames ? '' : 'name')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  BasketItemSnapshot clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  BasketItemSnapshot copyWith(void Function(BasketItemSnapshot) updates) =>
      super.copyWith((message) => updates(message as BasketItemSnapshot))
          as BasketItemSnapshot;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static BasketItemSnapshot create() => BasketItemSnapshot._();
  @$core.override
  BasketItemSnapshot createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static BasketItemSnapshot getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<BasketItemSnapshot>(create);
  static BasketItemSnapshot? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get id => $_getSZ(0);
  @$pb.TagNumber(1)
  set id($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasId() => $_has(0);
  @$pb.TagNumber(1)
  void clearId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get canonicalItemId => $_getSZ(1);
  @$pb.TagNumber(2)
  set canonicalItemId($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasCanonicalItemId() => $_has(1);
  @$pb.TagNumber(2)
  void clearCanonicalItemId() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.String get name => $_getSZ(2);
  @$pb.TagNumber(3)
  set name($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasName() => $_has(2);
  @$pb.TagNumber(3)
  void clearName() => $_clearField(3);
}

class ShopSnapshot extends $pb.GeneratedMessage {
  factory ShopSnapshot({
    $core.String? id,
    $core.String? name,
    $fixnum.Int64? version,
    $core.Iterable<$core.String>? orderedCanonicalItemIds,
  }) {
    final result = create();
    if (id != null) result.id = id;
    if (name != null) result.name = name;
    if (version != null) result.version = version;
    if (orderedCanonicalItemIds != null)
      result.orderedCanonicalItemIds.addAll(orderedCanonicalItemIds);
    return result;
  }

  ShopSnapshot._();

  factory ShopSnapshot.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory ShopSnapshot.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ShopSnapshot',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'shopping.sync.v1'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'id')
    ..aOS(2, _omitFieldNames ? '' : 'name')
    ..aInt64(3, _omitFieldNames ? '' : 'version')
    ..pPS(4, _omitFieldNames ? '' : 'orderedCanonicalItemIds')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ShopSnapshot clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ShopSnapshot copyWith(void Function(ShopSnapshot) updates) =>
      super.copyWith((message) => updates(message as ShopSnapshot))
          as ShopSnapshot;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static ShopSnapshot create() => ShopSnapshot._();
  @$core.override
  ShopSnapshot createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static ShopSnapshot getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ShopSnapshot>(create);
  static ShopSnapshot? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get id => $_getSZ(0);
  @$pb.TagNumber(1)
  set id($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasId() => $_has(0);
  @$pb.TagNumber(1)
  void clearId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get name => $_getSZ(1);
  @$pb.TagNumber(2)
  set name($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasName() => $_has(1);
  @$pb.TagNumber(2)
  void clearName() => $_clearField(2);

  @$pb.TagNumber(3)
  $fixnum.Int64 get version => $_getI64(2);
  @$pb.TagNumber(3)
  set version($fixnum.Int64 value) => $_setInt64(2, value);
  @$pb.TagNumber(3)
  $core.bool hasVersion() => $_has(2);
  @$pb.TagNumber(3)
  void clearVersion() => $_clearField(3);

  @$pb.TagNumber(4)
  $pb.PbList<$core.String> get orderedCanonicalItemIds => $_getList(3);
}

const $core.bool _omitFieldNames =
    $core.bool.fromEnvironment('protobuf.omit_field_names');
const $core.bool _omitMessageNames =
    $core.bool.fromEnvironment('protobuf.omit_message_names');
