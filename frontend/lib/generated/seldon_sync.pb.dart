// This is a generated file - do not edit.
//
// Generated from seldon_sync.proto.

// @dart = 3.3

// ignore_for_file: annotate_overrides, camel_case_types, comment_references
// ignore_for_file: constant_identifier_names
// ignore_for_file: curly_braces_in_flow_control_structures
// ignore_for_file: deprecated_member_use_from_same_package, library_prefixes
// ignore_for_file: non_constant_identifier_names, prefer_relative_imports

import 'dart:core' as $core;

import 'package:fixnum/fixnum.dart' as $fixnum;
import 'package:protobuf/protobuf.dart' as $pb;

import 'seldon_sync.pbenum.dart';

export 'package:protobuf/protobuf.dart' show GeneratedMessageGenericExtensions;

export 'seldon_sync.pbenum.dart';

enum CommandEnvelope_Command {
  createBasket,
  deleteBasket,
  createShop,
  deleteShop,
  addBasketItem,
  removeBasketItem,
  consumeBasketItem,
  renameBasket,
  renameShop,
  setBasketItemAmount,
  setShopLocation,
  moveBasketItem,
  notSet
}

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
    RenameBasket? renameBasket,
    RenameShop? renameShop,
    SetBasketItemAmount? setBasketItemAmount,
    SetShopLocation? setShopLocation,
    MoveBasketItem? moveBasketItem,
  }) {
    final result = CommandEnvelope._();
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
    if (renameBasket != null) result.renameBasket = renameBasket;
    if (renameShop != null) result.renameShop = renameShop;
    if (setBasketItemAmount != null)
      result.setBasketItemAmount = setBasketItemAmount;
    if (setShopLocation != null) result.setShopLocation = setShopLocation;
    if (moveBasketItem != null) result.moveBasketItem = moveBasketItem;
    return result;
  }

  CommandEnvelope._();

  factory CommandEnvelope.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CommandEnvelope()..mergeFromBuffer(data, registry);
  factory CommandEnvelope.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CommandEnvelope()..mergeFromJson(json, registry);

  static const $core.Map<$core.int, CommandEnvelope_Command>
      _CommandEnvelope_CommandByTag = {
    10: CommandEnvelope_Command.createBasket,
    11: CommandEnvelope_Command.deleteBasket,
    12: CommandEnvelope_Command.createShop,
    13: CommandEnvelope_Command.deleteShop,
    14: CommandEnvelope_Command.addBasketItem,
    15: CommandEnvelope_Command.removeBasketItem,
    16: CommandEnvelope_Command.consumeBasketItem,
    17: CommandEnvelope_Command.renameBasket,
    18: CommandEnvelope_Command.renameShop,
    19: CommandEnvelope_Command.setBasketItemAmount,
    20: CommandEnvelope_Command.setShopLocation,
    21: CommandEnvelope_Command.moveBasketItem,
    0: CommandEnvelope_Command.notSet
  };
  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'CommandEnvelope',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'seldon.sync.v1'),
      createEmptyInstance: CommandEnvelope.$_createMessage)
    ..oo(0, [10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21])
    ..aOS(1, _omitFieldNames ? '' : 'commandId')
    ..aOS(2, _omitFieldNames ? '' : 'deviceId')
    ..aInt64(3, _omitFieldNames ? '' : 'clientTimestampMs')
    ..aOM<CreateBasket>(10, _omitFieldNames ? '' : 'createBasket',
        subBuilder: CreateBasket.$_createMessage)
    ..aOM<DeleteBasket>(11, _omitFieldNames ? '' : 'deleteBasket',
        subBuilder: DeleteBasket.$_createMessage)
    ..aOM<CreateShop>(12, _omitFieldNames ? '' : 'createShop',
        subBuilder: CreateShop.$_createMessage)
    ..aOM<DeleteShop>(13, _omitFieldNames ? '' : 'deleteShop',
        subBuilder: DeleteShop.$_createMessage)
    ..aOM<AddBasketItem>(14, _omitFieldNames ? '' : 'addBasketItem',
        subBuilder: AddBasketItem.$_createMessage)
    ..aOM<RemoveBasketItem>(15, _omitFieldNames ? '' : 'removeBasketItem',
        subBuilder: RemoveBasketItem.$_createMessage)
    ..aOM<ConsumeBasketItem>(16, _omitFieldNames ? '' : 'consumeBasketItem',
        subBuilder: ConsumeBasketItem.$_createMessage)
    ..aOM<RenameBasket>(17, _omitFieldNames ? '' : 'renameBasket',
        subBuilder: RenameBasket.$_createMessage)
    ..aOM<RenameShop>(18, _omitFieldNames ? '' : 'renameShop',
        subBuilder: RenameShop.$_createMessage)
    ..aOM<SetBasketItemAmount>(19, _omitFieldNames ? '' : 'setBasketItemAmount',
        subBuilder: SetBasketItemAmount.$_createMessage)
    ..aOM<SetShopLocation>(20, _omitFieldNames ? '' : 'setShopLocation',
        subBuilder: SetShopLocation.$_createMessage)
    ..aOM<MoveBasketItem>(21, _omitFieldNames ? '' : 'moveBasketItem',
        subBuilder: MoveBasketItem.$_createMessage)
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
  @$core.Deprecated('Use CommandEnvelope() / CommandEnvelope.new instead')
  static CommandEnvelope create() => CommandEnvelope._();
  static $pb.GeneratedMessage $_createMessage() => CommandEnvelope._();
  @$core.override
  CommandEnvelope createEmptyInstance() => CommandEnvelope._();
  @$core.pragma('dart2js:noInline')
  static CommandEnvelope getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<CommandEnvelope>(
          CommandEnvelope.$_createMessage);
  static CommandEnvelope? _defaultInstance;

  @$pb.TagNumber(10)
  @$pb.TagNumber(11)
  @$pb.TagNumber(12)
  @$pb.TagNumber(13)
  @$pb.TagNumber(14)
  @$pb.TagNumber(15)
  @$pb.TagNumber(16)
  @$pb.TagNumber(17)
  @$pb.TagNumber(18)
  @$pb.TagNumber(19)
  @$pb.TagNumber(20)
  @$pb.TagNumber(21)
  CommandEnvelope_Command whichCommand() =>
      _CommandEnvelope_CommandByTag[$_whichOneof(0)]!;
  @$pb.TagNumber(10)
  @$pb.TagNumber(11)
  @$pb.TagNumber(12)
  @$pb.TagNumber(13)
  @$pb.TagNumber(14)
  @$pb.TagNumber(15)
  @$pb.TagNumber(16)
  @$pb.TagNumber(17)
  @$pb.TagNumber(18)
  @$pb.TagNumber(19)
  @$pb.TagNumber(20)
  @$pb.TagNumber(21)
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

  @$pb.TagNumber(17)
  RenameBasket get renameBasket => $_getN(10);
  @$pb.TagNumber(17)
  set renameBasket(RenameBasket value) => $_setField(17, value);
  @$pb.TagNumber(17)
  $core.bool hasRenameBasket() => $_has(10);
  @$pb.TagNumber(17)
  void clearRenameBasket() => $_clearField(17);
  @$pb.TagNumber(17)
  RenameBasket ensureRenameBasket() => $_ensure(10);

  @$pb.TagNumber(18)
  RenameShop get renameShop => $_getN(11);
  @$pb.TagNumber(18)
  set renameShop(RenameShop value) => $_setField(18, value);
  @$pb.TagNumber(18)
  $core.bool hasRenameShop() => $_has(11);
  @$pb.TagNumber(18)
  void clearRenameShop() => $_clearField(18);
  @$pb.TagNumber(18)
  RenameShop ensureRenameShop() => $_ensure(11);

  @$pb.TagNumber(19)
  SetBasketItemAmount get setBasketItemAmount => $_getN(12);
  @$pb.TagNumber(19)
  set setBasketItemAmount(SetBasketItemAmount value) => $_setField(19, value);
  @$pb.TagNumber(19)
  $core.bool hasSetBasketItemAmount() => $_has(12);
  @$pb.TagNumber(19)
  void clearSetBasketItemAmount() => $_clearField(19);
  @$pb.TagNumber(19)
  SetBasketItemAmount ensureSetBasketItemAmount() => $_ensure(12);

  @$pb.TagNumber(20)
  SetShopLocation get setShopLocation => $_getN(13);
  @$pb.TagNumber(20)
  set setShopLocation(SetShopLocation value) => $_setField(20, value);
  @$pb.TagNumber(20)
  $core.bool hasSetShopLocation() => $_has(13);
  @$pb.TagNumber(20)
  void clearSetShopLocation() => $_clearField(20);
  @$pb.TagNumber(20)
  SetShopLocation ensureSetShopLocation() => $_ensure(13);

  @$pb.TagNumber(21)
  MoveBasketItem get moveBasketItem => $_getN(14);
  @$pb.TagNumber(21)
  set moveBasketItem(MoveBasketItem value) => $_setField(21, value);
  @$pb.TagNumber(21)
  $core.bool hasMoveBasketItem() => $_has(14);
  @$pb.TagNumber(21)
  void clearMoveBasketItem() => $_clearField(21);
  @$pb.TagNumber(21)
  MoveBasketItem ensureMoveBasketItem() => $_ensure(14);
}

class CreateBasket extends $pb.GeneratedMessage {
  factory CreateBasket({
    $core.String? basketId,
    $core.String? name,
  }) {
    final result = CreateBasket._();
    if (basketId != null) result.basketId = basketId;
    if (name != null) result.name = name;
    return result;
  }

  CreateBasket._();

  factory CreateBasket.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CreateBasket()..mergeFromBuffer(data, registry);
  factory CreateBasket.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CreateBasket()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'CreateBasket',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'seldon.sync.v1'),
      createEmptyInstance: CreateBasket.$_createMessage)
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
  @$core.Deprecated('Use CreateBasket() / CreateBasket.new instead')
  static CreateBasket create() => CreateBasket._();
  static $pb.GeneratedMessage $_createMessage() => CreateBasket._();
  @$core.override
  CreateBasket createEmptyInstance() => CreateBasket._();
  @$core.pragma('dart2js:noInline')
  static CreateBasket getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<CreateBasket>(
          CreateBasket.$_createMessage);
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
    final result = DeleteBasket._();
    if (basketId != null) result.basketId = basketId;
    if (expectedVersion != null) result.expectedVersion = expectedVersion;
    return result;
  }

  DeleteBasket._();

  factory DeleteBasket.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      DeleteBasket()..mergeFromBuffer(data, registry);
  factory DeleteBasket.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      DeleteBasket()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'DeleteBasket',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'seldon.sync.v1'),
      createEmptyInstance: DeleteBasket.$_createMessage)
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
  @$core.Deprecated('Use DeleteBasket() / DeleteBasket.new instead')
  static DeleteBasket create() => DeleteBasket._();
  static $pb.GeneratedMessage $_createMessage() => DeleteBasket._();
  @$core.override
  DeleteBasket createEmptyInstance() => DeleteBasket._();
  @$core.pragma('dart2js:noInline')
  static DeleteBasket getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<DeleteBasket>(
          DeleteBasket.$_createMessage);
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

class RenameBasket extends $pb.GeneratedMessage {
  factory RenameBasket({
    $core.String? basketId,
    $core.String? name,
    $fixnum.Int64? expectedVersion,
  }) {
    final result = RenameBasket._();
    if (basketId != null) result.basketId = basketId;
    if (name != null) result.name = name;
    if (expectedVersion != null) result.expectedVersion = expectedVersion;
    return result;
  }

  RenameBasket._();

  factory RenameBasket.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RenameBasket()..mergeFromBuffer(data, registry);
  factory RenameBasket.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RenameBasket()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'RenameBasket',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'seldon.sync.v1'),
      createEmptyInstance: RenameBasket.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'basketId')
    ..aOS(2, _omitFieldNames ? '' : 'name')
    ..aInt64(3, _omitFieldNames ? '' : 'expectedVersion')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RenameBasket clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RenameBasket copyWith(void Function(RenameBasket) updates) =>
      super.copyWith((message) => updates(message as RenameBasket))
          as RenameBasket;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use RenameBasket() / RenameBasket.new instead')
  static RenameBasket create() => RenameBasket._();
  static $pb.GeneratedMessage $_createMessage() => RenameBasket._();
  @$core.override
  RenameBasket createEmptyInstance() => RenameBasket._();
  @$core.pragma('dart2js:noInline')
  static RenameBasket getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<RenameBasket>(
          RenameBasket.$_createMessage);
  static RenameBasket? _defaultInstance;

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

  @$pb.TagNumber(3)
  $fixnum.Int64 get expectedVersion => $_getI64(2);
  @$pb.TagNumber(3)
  set expectedVersion($fixnum.Int64 value) => $_setInt64(2, value);
  @$pb.TagNumber(3)
  $core.bool hasExpectedVersion() => $_has(2);
  @$pb.TagNumber(3)
  void clearExpectedVersion() => $_clearField(3);
}

class CreateShop extends $pb.GeneratedMessage {
  factory CreateShop({
    $core.String? shopId,
    $core.String? name,
  }) {
    final result = CreateShop._();
    if (shopId != null) result.shopId = shopId;
    if (name != null) result.name = name;
    return result;
  }

  CreateShop._();

  factory CreateShop.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CreateShop()..mergeFromBuffer(data, registry);
  factory CreateShop.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CreateShop()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'CreateShop',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'seldon.sync.v1'),
      createEmptyInstance: CreateShop.$_createMessage)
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
  @$core.Deprecated('Use CreateShop() / CreateShop.new instead')
  static CreateShop create() => CreateShop._();
  static $pb.GeneratedMessage $_createMessage() => CreateShop._();
  @$core.override
  CreateShop createEmptyInstance() => CreateShop._();
  @$core.pragma('dart2js:noInline')
  static CreateShop getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<CreateShop>(CreateShop.$_createMessage);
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
    final result = DeleteShop._();
    if (shopId != null) result.shopId = shopId;
    if (expectedVersion != null) result.expectedVersion = expectedVersion;
    return result;
  }

  DeleteShop._();

  factory DeleteShop.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      DeleteShop()..mergeFromBuffer(data, registry);
  factory DeleteShop.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      DeleteShop()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'DeleteShop',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'seldon.sync.v1'),
      createEmptyInstance: DeleteShop.$_createMessage)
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
  @$core.Deprecated('Use DeleteShop() / DeleteShop.new instead')
  static DeleteShop create() => DeleteShop._();
  static $pb.GeneratedMessage $_createMessage() => DeleteShop._();
  @$core.override
  DeleteShop createEmptyInstance() => DeleteShop._();
  @$core.pragma('dart2js:noInline')
  static DeleteShop getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<DeleteShop>(DeleteShop.$_createMessage);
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

class RenameShop extends $pb.GeneratedMessage {
  factory RenameShop({
    $core.String? shopId,
    $core.String? name,
    $fixnum.Int64? expectedVersion,
  }) {
    final result = RenameShop._();
    if (shopId != null) result.shopId = shopId;
    if (name != null) result.name = name;
    if (expectedVersion != null) result.expectedVersion = expectedVersion;
    return result;
  }

  RenameShop._();

  factory RenameShop.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RenameShop()..mergeFromBuffer(data, registry);
  factory RenameShop.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RenameShop()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'RenameShop',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'seldon.sync.v1'),
      createEmptyInstance: RenameShop.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'shopId')
    ..aOS(2, _omitFieldNames ? '' : 'name')
    ..aInt64(3, _omitFieldNames ? '' : 'expectedVersion')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RenameShop clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RenameShop copyWith(void Function(RenameShop) updates) =>
      super.copyWith((message) => updates(message as RenameShop)) as RenameShop;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use RenameShop() / RenameShop.new instead')
  static RenameShop create() => RenameShop._();
  static $pb.GeneratedMessage $_createMessage() => RenameShop._();
  @$core.override
  RenameShop createEmptyInstance() => RenameShop._();
  @$core.pragma('dart2js:noInline')
  static RenameShop getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<RenameShop>(RenameShop.$_createMessage);
  static RenameShop? _defaultInstance;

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

  @$pb.TagNumber(3)
  $fixnum.Int64 get expectedVersion => $_getI64(2);
  @$pb.TagNumber(3)
  set expectedVersion($fixnum.Int64 value) => $_setInt64(2, value);
  @$pb.TagNumber(3)
  $core.bool hasExpectedVersion() => $_has(2);
  @$pb.TagNumber(3)
  void clearExpectedVersion() => $_clearField(3);
}

class ShopLocation extends $pb.GeneratedMessage {
  factory ShopLocation({
    $core.double? latitude,
    $core.double? longitude,
  }) {
    final result = ShopLocation._();
    if (latitude != null) result.latitude = latitude;
    if (longitude != null) result.longitude = longitude;
    return result;
  }

  ShopLocation._();

  factory ShopLocation.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ShopLocation()..mergeFromBuffer(data, registry);
  factory ShopLocation.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ShopLocation()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ShopLocation',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'seldon.sync.v1'),
      createEmptyInstance: ShopLocation.$_createMessage)
    ..aD(1, _omitFieldNames ? '' : 'latitude')
    ..aD(2, _omitFieldNames ? '' : 'longitude')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ShopLocation clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ShopLocation copyWith(void Function(ShopLocation) updates) =>
      super.copyWith((message) => updates(message as ShopLocation))
          as ShopLocation;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use ShopLocation() / ShopLocation.new instead')
  static ShopLocation create() => ShopLocation._();
  static $pb.GeneratedMessage $_createMessage() => ShopLocation._();
  @$core.override
  ShopLocation createEmptyInstance() => ShopLocation._();
  @$core.pragma('dart2js:noInline')
  static ShopLocation getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<ShopLocation>(
          ShopLocation.$_createMessage);
  static ShopLocation? _defaultInstance;

  @$pb.TagNumber(1)
  $core.double get latitude => $_getN(0);
  @$pb.TagNumber(1)
  set latitude($core.double value) => $_setDouble(0, value);
  @$pb.TagNumber(1)
  $core.bool hasLatitude() => $_has(0);
  @$pb.TagNumber(1)
  void clearLatitude() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.double get longitude => $_getN(1);
  @$pb.TagNumber(2)
  set longitude($core.double value) => $_setDouble(1, value);
  @$pb.TagNumber(2)
  $core.bool hasLongitude() => $_has(1);
  @$pb.TagNumber(2)
  void clearLongitude() => $_clearField(2);
}

class SetShopLocation extends $pb.GeneratedMessage {
  factory SetShopLocation({
    $core.String? shopId,
    ShopLocation? location,
    $fixnum.Int64? expectedVersion,
  }) {
    final result = SetShopLocation._();
    if (shopId != null) result.shopId = shopId;
    if (location != null) result.location = location;
    if (expectedVersion != null) result.expectedVersion = expectedVersion;
    return result;
  }

  SetShopLocation._();

  factory SetShopLocation.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SetShopLocation()..mergeFromBuffer(data, registry);
  factory SetShopLocation.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SetShopLocation()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'SetShopLocation',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'seldon.sync.v1'),
      createEmptyInstance: SetShopLocation.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'shopId')
    ..aOM<ShopLocation>(2, _omitFieldNames ? '' : 'location',
        subBuilder: ShopLocation.$_createMessage)
    ..aInt64(3, _omitFieldNames ? '' : 'expectedVersion')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SetShopLocation clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SetShopLocation copyWith(void Function(SetShopLocation) updates) =>
      super.copyWith((message) => updates(message as SetShopLocation))
          as SetShopLocation;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use SetShopLocation() / SetShopLocation.new instead')
  static SetShopLocation create() => SetShopLocation._();
  static $pb.GeneratedMessage $_createMessage() => SetShopLocation._();
  @$core.override
  SetShopLocation createEmptyInstance() => SetShopLocation._();
  @$core.pragma('dart2js:noInline')
  static SetShopLocation getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<SetShopLocation>(
          SetShopLocation.$_createMessage);
  static SetShopLocation? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get shopId => $_getSZ(0);
  @$pb.TagNumber(1)
  set shopId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasShopId() => $_has(0);
  @$pb.TagNumber(1)
  void clearShopId() => $_clearField(1);

  /// Absent clears the location.
  @$pb.TagNumber(2)
  ShopLocation get location => $_getN(1);
  @$pb.TagNumber(2)
  set location(ShopLocation value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasLocation() => $_has(1);
  @$pb.TagNumber(2)
  void clearLocation() => $_clearField(2);
  @$pb.TagNumber(2)
  ShopLocation ensureLocation() => $_ensure(1);

  @$pb.TagNumber(3)
  $fixnum.Int64 get expectedVersion => $_getI64(2);
  @$pb.TagNumber(3)
  set expectedVersion($fixnum.Int64 value) => $_setInt64(2, value);
  @$pb.TagNumber(3)
  $core.bool hasExpectedVersion() => $_has(2);
  @$pb.TagNumber(3)
  void clearExpectedVersion() => $_clearField(3);
}

class AddBasketItem extends $pb.GeneratedMessage {
  factory AddBasketItem({
    $core.String? basketId,
    $core.String? basketItemId,
    $core.String? itemName,
    $fixnum.Int64? expectedBasketVersion,
    $core.String? amount,
  }) {
    final result = AddBasketItem._();
    if (basketId != null) result.basketId = basketId;
    if (basketItemId != null) result.basketItemId = basketItemId;
    if (itemName != null) result.itemName = itemName;
    if (expectedBasketVersion != null)
      result.expectedBasketVersion = expectedBasketVersion;
    if (amount != null) result.amount = amount;
    return result;
  }

  AddBasketItem._();

  factory AddBasketItem.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      AddBasketItem()..mergeFromBuffer(data, registry);
  factory AddBasketItem.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      AddBasketItem()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'AddBasketItem',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'seldon.sync.v1'),
      createEmptyInstance: AddBasketItem.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'basketId')
    ..aOS(2, _omitFieldNames ? '' : 'basketItemId')
    ..aOS(3, _omitFieldNames ? '' : 'itemName')
    ..aInt64(4, _omitFieldNames ? '' : 'expectedBasketVersion')
    ..aOS(5, _omitFieldNames ? '' : 'amount')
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
  @$core.Deprecated('Use AddBasketItem() / AddBasketItem.new instead')
  static AddBasketItem create() => AddBasketItem._();
  static $pb.GeneratedMessage $_createMessage() => AddBasketItem._();
  @$core.override
  AddBasketItem createEmptyInstance() => AddBasketItem._();
  @$core.pragma('dart2js:noInline')
  static AddBasketItem getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<AddBasketItem>(
          AddBasketItem.$_createMessage);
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

  @$pb.TagNumber(5)
  $core.String get amount => $_getSZ(4);
  @$pb.TagNumber(5)
  set amount($core.String value) => $_setString(4, value);
  @$pb.TagNumber(5)
  $core.bool hasAmount() => $_has(4);
  @$pb.TagNumber(5)
  void clearAmount() => $_clearField(5);
}

class SetBasketItemAmount extends $pb.GeneratedMessage {
  factory SetBasketItemAmount({
    $core.String? basketId,
    $core.String? basketItemId,
    $core.String? amount,
    $fixnum.Int64? expectedBasketVersion,
  }) {
    final result = SetBasketItemAmount._();
    if (basketId != null) result.basketId = basketId;
    if (basketItemId != null) result.basketItemId = basketItemId;
    if (amount != null) result.amount = amount;
    if (expectedBasketVersion != null)
      result.expectedBasketVersion = expectedBasketVersion;
    return result;
  }

  SetBasketItemAmount._();

  factory SetBasketItemAmount.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SetBasketItemAmount()..mergeFromBuffer(data, registry);
  factory SetBasketItemAmount.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SetBasketItemAmount()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'SetBasketItemAmount',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'seldon.sync.v1'),
      createEmptyInstance: SetBasketItemAmount.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'basketId')
    ..aOS(2, _omitFieldNames ? '' : 'basketItemId')
    ..aOS(3, _omitFieldNames ? '' : 'amount')
    ..aInt64(4, _omitFieldNames ? '' : 'expectedBasketVersion')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SetBasketItemAmount clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SetBasketItemAmount copyWith(void Function(SetBasketItemAmount) updates) =>
      super.copyWith((message) => updates(message as SetBasketItemAmount))
          as SetBasketItemAmount;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core
      .Deprecated('Use SetBasketItemAmount() / SetBasketItemAmount.new instead')
  static SetBasketItemAmount create() => SetBasketItemAmount._();
  static $pb.GeneratedMessage $_createMessage() => SetBasketItemAmount._();
  @$core.override
  SetBasketItemAmount createEmptyInstance() => SetBasketItemAmount._();
  @$core.pragma('dart2js:noInline')
  static SetBasketItemAmount getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<SetBasketItemAmount>(
          SetBasketItemAmount.$_createMessage);
  static SetBasketItemAmount? _defaultInstance;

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
  $core.String get amount => $_getSZ(2);
  @$pb.TagNumber(3)
  set amount($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasAmount() => $_has(2);
  @$pb.TagNumber(3)
  void clearAmount() => $_clearField(3);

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
    final result = RemoveBasketItem._();
    if (basketId != null) result.basketId = basketId;
    if (basketItemId != null) result.basketItemId = basketItemId;
    if (expectedBasketVersion != null)
      result.expectedBasketVersion = expectedBasketVersion;
    return result;
  }

  RemoveBasketItem._();

  factory RemoveBasketItem.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RemoveBasketItem()..mergeFromBuffer(data, registry);
  factory RemoveBasketItem.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RemoveBasketItem()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'RemoveBasketItem',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'seldon.sync.v1'),
      createEmptyInstance: RemoveBasketItem.$_createMessage)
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
  @$core.Deprecated('Use RemoveBasketItem() / RemoveBasketItem.new instead')
  static RemoveBasketItem create() => RemoveBasketItem._();
  static $pb.GeneratedMessage $_createMessage() => RemoveBasketItem._();
  @$core.override
  RemoveBasketItem createEmptyInstance() => RemoveBasketItem._();
  @$core.pragma('dart2js:noInline')
  static RemoveBasketItem getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<RemoveBasketItem>(
          RemoveBasketItem.$_createMessage);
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

/// Merges into the target's entry for the same item; the moved amount wins unless empty.
class MoveBasketItem extends $pb.GeneratedMessage {
  factory MoveBasketItem({
    $core.String? sourceBasketId,
    $core.String? basketItemId,
    $fixnum.Int64? expectedSourceVersion,
    $core.String? targetBasketId,
    $core.String? targetBasketItemId,
    $fixnum.Int64? expectedTargetVersion,
  }) {
    final result = MoveBasketItem._();
    if (sourceBasketId != null) result.sourceBasketId = sourceBasketId;
    if (basketItemId != null) result.basketItemId = basketItemId;
    if (expectedSourceVersion != null)
      result.expectedSourceVersion = expectedSourceVersion;
    if (targetBasketId != null) result.targetBasketId = targetBasketId;
    if (targetBasketItemId != null)
      result.targetBasketItemId = targetBasketItemId;
    if (expectedTargetVersion != null)
      result.expectedTargetVersion = expectedTargetVersion;
    return result;
  }

  MoveBasketItem._();

  factory MoveBasketItem.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      MoveBasketItem()..mergeFromBuffer(data, registry);
  factory MoveBasketItem.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      MoveBasketItem()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'MoveBasketItem',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'seldon.sync.v1'),
      createEmptyInstance: MoveBasketItem.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'sourceBasketId')
    ..aOS(2, _omitFieldNames ? '' : 'basketItemId')
    ..aInt64(3, _omitFieldNames ? '' : 'expectedSourceVersion')
    ..aOS(4, _omitFieldNames ? '' : 'targetBasketId')
    ..aOS(5, _omitFieldNames ? '' : 'targetBasketItemId')
    ..aInt64(6, _omitFieldNames ? '' : 'expectedTargetVersion')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MoveBasketItem clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MoveBasketItem copyWith(void Function(MoveBasketItem) updates) =>
      super.copyWith((message) => updates(message as MoveBasketItem))
          as MoveBasketItem;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use MoveBasketItem() / MoveBasketItem.new instead')
  static MoveBasketItem create() => MoveBasketItem._();
  static $pb.GeneratedMessage $_createMessage() => MoveBasketItem._();
  @$core.override
  MoveBasketItem createEmptyInstance() => MoveBasketItem._();
  @$core.pragma('dart2js:noInline')
  static MoveBasketItem getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<MoveBasketItem>(
          MoveBasketItem.$_createMessage);
  static MoveBasketItem? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get sourceBasketId => $_getSZ(0);
  @$pb.TagNumber(1)
  set sourceBasketId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasSourceBasketId() => $_has(0);
  @$pb.TagNumber(1)
  void clearSourceBasketId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get basketItemId => $_getSZ(1);
  @$pb.TagNumber(2)
  set basketItemId($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasBasketItemId() => $_has(1);
  @$pb.TagNumber(2)
  void clearBasketItemId() => $_clearField(2);

  @$pb.TagNumber(3)
  $fixnum.Int64 get expectedSourceVersion => $_getI64(2);
  @$pb.TagNumber(3)
  set expectedSourceVersion($fixnum.Int64 value) => $_setInt64(2, value);
  @$pb.TagNumber(3)
  $core.bool hasExpectedSourceVersion() => $_has(2);
  @$pb.TagNumber(3)
  void clearExpectedSourceVersion() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.String get targetBasketId => $_getSZ(3);
  @$pb.TagNumber(4)
  set targetBasketId($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasTargetBasketId() => $_has(3);
  @$pb.TagNumber(4)
  void clearTargetBasketId() => $_clearField(4);

  @$pb.TagNumber(5)
  $core.String get targetBasketItemId => $_getSZ(4);
  @$pb.TagNumber(5)
  set targetBasketItemId($core.String value) => $_setString(4, value);
  @$pb.TagNumber(5)
  $core.bool hasTargetBasketItemId() => $_has(4);
  @$pb.TagNumber(5)
  void clearTargetBasketItemId() => $_clearField(5);

  @$pb.TagNumber(6)
  $fixnum.Int64 get expectedTargetVersion => $_getI64(5);
  @$pb.TagNumber(6)
  set expectedTargetVersion($fixnum.Int64 value) => $_setInt64(5, value);
  @$pb.TagNumber(6)
  $core.bool hasExpectedTargetVersion() => $_has(5);
  @$pb.TagNumber(6)
  void clearExpectedTargetVersion() => $_clearField(6);
}

class ConsumeBasketItem extends $pb.GeneratedMessage {
  factory ConsumeBasketItem({
    $core.String? basketId,
    $core.String? basketItemId,
    $core.String? shopId,
    $fixnum.Int64? expectedBasketVersion,
  }) {
    final result = ConsumeBasketItem._();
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
      ConsumeBasketItem()..mergeFromBuffer(data, registry);
  factory ConsumeBasketItem.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ConsumeBasketItem()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ConsumeBasketItem',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'seldon.sync.v1'),
      createEmptyInstance: ConsumeBasketItem.$_createMessage)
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
  @$core.Deprecated('Use ConsumeBasketItem() / ConsumeBasketItem.new instead')
  static ConsumeBasketItem create() => ConsumeBasketItem._();
  static $pb.GeneratedMessage $_createMessage() => ConsumeBasketItem._();
  @$core.override
  ConsumeBasketItem createEmptyInstance() => ConsumeBasketItem._();
  @$core.pragma('dart2js:noInline')
  static ConsumeBasketItem getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<ConsumeBasketItem>(
          ConsumeBasketItem.$_createMessage);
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
    final result = CommandResult._();
    if (commandId != null) result.commandId = commandId;
    if (status != null) result.status = status;
    if (rejectionCode != null) result.rejectionCode = rejectionCode;
    if (rejectionMessage != null) result.rejectionMessage = rejectionMessage;
    return result;
  }

  CommandResult._();

  factory CommandResult.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CommandResult()..mergeFromBuffer(data, registry);
  factory CommandResult.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CommandResult()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'CommandResult',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'seldon.sync.v1'),
      createEmptyInstance: CommandResult.$_createMessage)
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
  @$core.Deprecated('Use CommandResult() / CommandResult.new instead')
  static CommandResult create() => CommandResult._();
  static $pb.GeneratedMessage $_createMessage() => CommandResult._();
  @$core.override
  CommandResult createEmptyInstance() => CommandResult._();
  @$core.pragma('dart2js:noInline')
  static CommandResult getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<CommandResult>(
          CommandResult.$_createMessage);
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
    final result = PushCommandsRequest._();
    if (commands != null) result.commands.addAll(commands);
    return result;
  }

  PushCommandsRequest._();

  factory PushCommandsRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PushCommandsRequest()..mergeFromBuffer(data, registry);
  factory PushCommandsRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PushCommandsRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'PushCommandsRequest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'seldon.sync.v1'),
      createEmptyInstance: PushCommandsRequest.$_createMessage)
    ..pPM<CommandEnvelope>(1, _omitFieldNames ? '' : 'commands',
        subBuilder: CommandEnvelope.$_createMessage)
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
  @$core
      .Deprecated('Use PushCommandsRequest() / PushCommandsRequest.new instead')
  static PushCommandsRequest create() => PushCommandsRequest._();
  static $pb.GeneratedMessage $_createMessage() => PushCommandsRequest._();
  @$core.override
  PushCommandsRequest createEmptyInstance() => PushCommandsRequest._();
  @$core.pragma('dart2js:noInline')
  static PushCommandsRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<PushCommandsRequest>(
          PushCommandsRequest.$_createMessage);
  static PushCommandsRequest? _defaultInstance;

  @$pb.TagNumber(1)
  $pb.PbList<CommandEnvelope> get commands => $_getList(0);
}

class PushCommandsResponse extends $pb.GeneratedMessage {
  factory PushCommandsResponse({
    $core.Iterable<CommandResult>? results,
  }) {
    final result = PushCommandsResponse._();
    if (results != null) result.results.addAll(results);
    return result;
  }

  PushCommandsResponse._();

  factory PushCommandsResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PushCommandsResponse()..mergeFromBuffer(data, registry);
  factory PushCommandsResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PushCommandsResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'PushCommandsResponse',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'seldon.sync.v1'),
      createEmptyInstance: PushCommandsResponse.$_createMessage)
    ..pPM<CommandResult>(1, _omitFieldNames ? '' : 'results',
        subBuilder: CommandResult.$_createMessage)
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
  @$core.Deprecated(
      'Use PushCommandsResponse() / PushCommandsResponse.new instead')
  static PushCommandsResponse create() => PushCommandsResponse._();
  static $pb.GeneratedMessage $_createMessage() => PushCommandsResponse._();
  @$core.override
  PushCommandsResponse createEmptyInstance() => PushCommandsResponse._();
  @$core.pragma('dart2js:noInline')
  static PushCommandsResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<PushCommandsResponse>(
          PushCommandsResponse.$_createMessage);
  static PushCommandsResponse? _defaultInstance;

  @$pb.TagNumber(1)
  $pb.PbList<CommandResult> get results => $_getList(0);
}

class PullChangesRequest extends $pb.GeneratedMessage {
  factory PullChangesRequest({
    $fixnum.Int64? afterCursor,
    $core.int? limit,
  }) {
    final result = PullChangesRequest._();
    if (afterCursor != null) result.afterCursor = afterCursor;
    if (limit != null) result.limit = limit;
    return result;
  }

  PullChangesRequest._();

  factory PullChangesRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PullChangesRequest()..mergeFromBuffer(data, registry);
  factory PullChangesRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PullChangesRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'PullChangesRequest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'seldon.sync.v1'),
      createEmptyInstance: PullChangesRequest.$_createMessage)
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
  @$core.Deprecated('Use PullChangesRequest() / PullChangesRequest.new instead')
  static PullChangesRequest create() => PullChangesRequest._();
  static $pb.GeneratedMessage $_createMessage() => PullChangesRequest._();
  @$core.override
  PullChangesRequest createEmptyInstance() => PullChangesRequest._();
  @$core.pragma('dart2js:noInline')
  static PullChangesRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<PullChangesRequest>(
          PullChangesRequest.$_createMessage);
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
    LiveEntities? liveEntities,
  }) {
    final result = PullChangesResponse._();
    if (changes != null) result.changes.addAll(changes);
    if (nextCursor != null) result.nextCursor = nextCursor;
    if (hasMore != null) result.hasMore = hasMore;
    if (liveEntities != null) result.liveEntities = liveEntities;
    return result;
  }

  PullChangesResponse._();

  factory PullChangesResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PullChangesResponse()..mergeFromBuffer(data, registry);
  factory PullChangesResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PullChangesResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'PullChangesResponse',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'seldon.sync.v1'),
      createEmptyInstance: PullChangesResponse.$_createMessage)
    ..pPM<ChangeEnvelope>(1, _omitFieldNames ? '' : 'changes',
        subBuilder: ChangeEnvelope.$_createMessage)
    ..aInt64(2, _omitFieldNames ? '' : 'nextCursor')
    ..aOB(3, _omitFieldNames ? '' : 'hasMore')
    ..aOM<LiveEntities>(4, _omitFieldNames ? '' : 'liveEntities',
        subBuilder: LiveEntities.$_createMessage)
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
  @$core
      .Deprecated('Use PullChangesResponse() / PullChangesResponse.new instead')
  static PullChangesResponse create() => PullChangesResponse._();
  static $pb.GeneratedMessage $_createMessage() => PullChangesResponse._();
  @$core.override
  PullChangesResponse createEmptyInstance() => PullChangesResponse._();
  @$core.pragma('dart2js:noInline')
  static PullChangesResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<PullChangesResponse>(
          PullChangesResponse.$_createMessage);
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

  @$pb.TagNumber(4)
  LiveEntities get liveEntities => $_getN(3);
  @$pb.TagNumber(4)
  set liveEntities(LiveEntities value) => $_setField(4, value);
  @$pb.TagNumber(4)
  $core.bool hasLiveEntities() => $_has(3);
  @$pb.TagNumber(4)
  void clearLiveEntities() => $_clearField(4);
  @$pb.TagNumber(4)
  LiveEntities ensureLiveEntities() => $_ensure(3);
}

class LiveEntities extends $pb.GeneratedMessage {
  factory LiveEntities({
    $core.Iterable<LiveEntity>? entities,
  }) {
    final result = LiveEntities._();
    if (entities != null) result.entities.addAll(entities);
    return result;
  }

  LiveEntities._();

  factory LiveEntities.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      LiveEntities()..mergeFromBuffer(data, registry);
  factory LiveEntities.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      LiveEntities()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'LiveEntities',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'seldon.sync.v1'),
      createEmptyInstance: LiveEntities.$_createMessage)
    ..pPM<LiveEntity>(1, _omitFieldNames ? '' : 'entities',
        subBuilder: LiveEntity.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  LiveEntities clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  LiveEntities copyWith(void Function(LiveEntities) updates) =>
      super.copyWith((message) => updates(message as LiveEntities))
          as LiveEntities;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use LiveEntities() / LiveEntities.new instead')
  static LiveEntities create() => LiveEntities._();
  static $pb.GeneratedMessage $_createMessage() => LiveEntities._();
  @$core.override
  LiveEntities createEmptyInstance() => LiveEntities._();
  @$core.pragma('dart2js:noInline')
  static LiveEntities getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<LiveEntities>(
          LiveEntities.$_createMessage);
  static LiveEntities? _defaultInstance;

  @$pb.TagNumber(1)
  $pb.PbList<LiveEntity> get entities => $_getList(0);
}

class LiveEntity extends $pb.GeneratedMessage {
  factory LiveEntity({
    EntityType? entityType,
    $core.String? id,
    $fixnum.Int64? version,
    $core.int? memberCount,
  }) {
    final result = LiveEntity._();
    if (entityType != null) result.entityType = entityType;
    if (id != null) result.id = id;
    if (version != null) result.version = version;
    if (memberCount != null) result.memberCount = memberCount;
    return result;
  }

  LiveEntity._();

  factory LiveEntity.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      LiveEntity()..mergeFromBuffer(data, registry);
  factory LiveEntity.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      LiveEntity()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'LiveEntity',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'seldon.sync.v1'),
      createEmptyInstance: LiveEntity.$_createMessage)
    ..aE<EntityType>(1, _omitFieldNames ? '' : 'entityType',
        enumValues: EntityType.values)
    ..aOS(2, _omitFieldNames ? '' : 'id')
    ..aInt64(3, _omitFieldNames ? '' : 'version')
    ..aI(4, _omitFieldNames ? '' : 'memberCount')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  LiveEntity clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  LiveEntity copyWith(void Function(LiveEntity) updates) =>
      super.copyWith((message) => updates(message as LiveEntity)) as LiveEntity;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use LiveEntity() / LiveEntity.new instead')
  static LiveEntity create() => LiveEntity._();
  static $pb.GeneratedMessage $_createMessage() => LiveEntity._();
  @$core.override
  LiveEntity createEmptyInstance() => LiveEntity._();
  @$core.pragma('dart2js:noInline')
  static LiveEntity getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<LiveEntity>(LiveEntity.$_createMessage);
  static LiveEntity? _defaultInstance;

  @$pb.TagNumber(1)
  EntityType get entityType => $_getN(0);
  @$pb.TagNumber(1)
  set entityType(EntityType value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasEntityType() => $_has(0);
  @$pb.TagNumber(1)
  void clearEntityType() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get id => $_getSZ(1);
  @$pb.TagNumber(2)
  set id($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasId() => $_has(1);
  @$pb.TagNumber(2)
  void clearId() => $_clearField(2);

  @$pb.TagNumber(3)
  $fixnum.Int64 get version => $_getI64(2);
  @$pb.TagNumber(3)
  set version($fixnum.Int64 value) => $_setInt64(2, value);
  @$pb.TagNumber(3)
  $core.bool hasVersion() => $_has(2);
  @$pb.TagNumber(3)
  void clearVersion() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.int get memberCount => $_getIZ(3);
  @$pb.TagNumber(4)
  set memberCount($core.int value) => $_setSignedInt32(3, value);
  @$pb.TagNumber(4)
  $core.bool hasMemberCount() => $_has(3);
  @$pb.TagNumber(4)
  void clearMemberCount() => $_clearField(4);
}

class SyncStateResponse extends $pb.GeneratedMessage {
  factory SyncStateResponse({
    $core.Iterable<BasketSnapshot>? baskets,
    $core.Iterable<ShopSnapshot>? shops,
    $fixnum.Int64? cursor,
  }) {
    final result = SyncStateResponse._();
    if (baskets != null) result.baskets.addAll(baskets);
    if (shops != null) result.shops.addAll(shops);
    if (cursor != null) result.cursor = cursor;
    return result;
  }

  SyncStateResponse._();

  factory SyncStateResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SyncStateResponse()..mergeFromBuffer(data, registry);
  factory SyncStateResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SyncStateResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'SyncStateResponse',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'seldon.sync.v1'),
      createEmptyInstance: SyncStateResponse.$_createMessage)
    ..pPM<BasketSnapshot>(1, _omitFieldNames ? '' : 'baskets',
        subBuilder: BasketSnapshot.$_createMessage)
    ..pPM<ShopSnapshot>(2, _omitFieldNames ? '' : 'shops',
        subBuilder: ShopSnapshot.$_createMessage)
    ..aInt64(3, _omitFieldNames ? '' : 'cursor')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SyncStateResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SyncStateResponse copyWith(void Function(SyncStateResponse) updates) =>
      super.copyWith((message) => updates(message as SyncStateResponse))
          as SyncStateResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use SyncStateResponse() / SyncStateResponse.new instead')
  static SyncStateResponse create() => SyncStateResponse._();
  static $pb.GeneratedMessage $_createMessage() => SyncStateResponse._();
  @$core.override
  SyncStateResponse createEmptyInstance() => SyncStateResponse._();
  @$core.pragma('dart2js:noInline')
  static SyncStateResponse getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<SyncStateResponse>(
          SyncStateResponse.$_createMessage);
  static SyncStateResponse? _defaultInstance;

  @$pb.TagNumber(1)
  $pb.PbList<BasketSnapshot> get baskets => $_getList(0);

  @$pb.TagNumber(2)
  $pb.PbList<ShopSnapshot> get shops => $_getList(1);

  @$pb.TagNumber(3)
  $fixnum.Int64 get cursor => $_getI64(2);
  @$pb.TagNumber(3)
  set cursor($fixnum.Int64 value) => $_setInt64(2, value);
  @$pb.TagNumber(3)
  $core.bool hasCursor() => $_has(2);
  @$pb.TagNumber(3)
  void clearCursor() => $_clearField(3);
}

enum ChangeEnvelope_Change { basket, shop, notSet }

class ChangeEnvelope extends $pb.GeneratedMessage {
  factory ChangeEnvelope({
    $fixnum.Int64? cursor,
    $core.String? commandId,
    $fixnum.Int64? createdAtMs,
    BasketChange? basket,
    ShopChange? shop,
  }) {
    final result = ChangeEnvelope._();
    if (cursor != null) result.cursor = cursor;
    if (commandId != null) result.commandId = commandId;
    if (createdAtMs != null) result.createdAtMs = createdAtMs;
    if (basket != null) result.basket = basket;
    if (shop != null) result.shop = shop;
    return result;
  }

  ChangeEnvelope._();

  factory ChangeEnvelope.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ChangeEnvelope()..mergeFromBuffer(data, registry);
  factory ChangeEnvelope.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ChangeEnvelope()..mergeFromJson(json, registry);

  static const $core.Map<$core.int, ChangeEnvelope_Change>
      _ChangeEnvelope_ChangeByTag = {
    10: ChangeEnvelope_Change.basket,
    11: ChangeEnvelope_Change.shop,
    0: ChangeEnvelope_Change.notSet
  };
  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ChangeEnvelope',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'seldon.sync.v1'),
      createEmptyInstance: ChangeEnvelope.$_createMessage)
    ..oo(0, [10, 11])
    ..aInt64(1, _omitFieldNames ? '' : 'cursor')
    ..aOS(2, _omitFieldNames ? '' : 'commandId')
    ..aInt64(3, _omitFieldNames ? '' : 'createdAtMs')
    ..aOM<BasketChange>(10, _omitFieldNames ? '' : 'basket',
        subBuilder: BasketChange.$_createMessage)
    ..aOM<ShopChange>(11, _omitFieldNames ? '' : 'shop',
        subBuilder: ShopChange.$_createMessage)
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
  @$core.Deprecated('Use ChangeEnvelope() / ChangeEnvelope.new instead')
  static ChangeEnvelope create() => ChangeEnvelope._();
  static $pb.GeneratedMessage $_createMessage() => ChangeEnvelope._();
  @$core.override
  ChangeEnvelope createEmptyInstance() => ChangeEnvelope._();
  @$core.pragma('dart2js:noInline')
  static ChangeEnvelope getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<ChangeEnvelope>(
          ChangeEnvelope.$_createMessage);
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

  /// By the server's clock; 0 from servers that predate it.
  @$pb.TagNumber(3)
  $fixnum.Int64 get createdAtMs => $_getI64(2);
  @$pb.TagNumber(3)
  set createdAtMs($fixnum.Int64 value) => $_setInt64(2, value);
  @$pb.TagNumber(3)
  $core.bool hasCreatedAtMs() => $_has(2);
  @$pb.TagNumber(3)
  void clearCreatedAtMs() => $_clearField(3);

  @$pb.TagNumber(10)
  BasketChange get basket => $_getN(3);
  @$pb.TagNumber(10)
  set basket(BasketChange value) => $_setField(10, value);
  @$pb.TagNumber(10)
  $core.bool hasBasket() => $_has(3);
  @$pb.TagNumber(10)
  void clearBasket() => $_clearField(10);
  @$pb.TagNumber(10)
  BasketChange ensureBasket() => $_ensure(3);

  @$pb.TagNumber(11)
  ShopChange get shop => $_getN(4);
  @$pb.TagNumber(11)
  set shop(ShopChange value) => $_setField(11, value);
  @$pb.TagNumber(11)
  $core.bool hasShop() => $_has(4);
  @$pb.TagNumber(11)
  void clearShop() => $_clearField(11);
  @$pb.TagNumber(11)
  ShopChange ensureShop() => $_ensure(4);
}

class BasketChange extends $pb.GeneratedMessage {
  factory BasketChange({
    ChangeOperation? operation,
    BasketSnapshot? snapshot,
    $core.String? basketId,
    $fixnum.Int64? version,
    $core.Iterable<$core.String>? movedOutItemIds,
  }) {
    final result = BasketChange._();
    if (operation != null) result.operation = operation;
    if (snapshot != null) result.snapshot = snapshot;
    if (basketId != null) result.basketId = basketId;
    if (version != null) result.version = version;
    if (movedOutItemIds != null) result.movedOutItemIds.addAll(movedOutItemIds);
    return result;
  }

  BasketChange._();

  factory BasketChange.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      BasketChange()..mergeFromBuffer(data, registry);
  factory BasketChange.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      BasketChange()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'BasketChange',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'seldon.sync.v1'),
      createEmptyInstance: BasketChange.$_createMessage)
    ..aE<ChangeOperation>(1, _omitFieldNames ? '' : 'operation',
        enumValues: ChangeOperation.values)
    ..aOM<BasketSnapshot>(2, _omitFieldNames ? '' : 'snapshot',
        subBuilder: BasketSnapshot.$_createMessage)
    ..aOS(3, _omitFieldNames ? '' : 'basketId')
    ..aInt64(4, _omitFieldNames ? '' : 'version')
    ..pPS(5, _omitFieldNames ? '' : 'movedOutItemIds')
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
  @$core.Deprecated('Use BasketChange() / BasketChange.new instead')
  static BasketChange create() => BasketChange._();
  static $pb.GeneratedMessage $_createMessage() => BasketChange._();
  @$core.override
  BasketChange createEmptyInstance() => BasketChange._();
  @$core.pragma('dart2js:noInline')
  static BasketChange getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<BasketChange>(
          BasketChange.$_createMessage);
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

  @$pb.TagNumber(5)
  $pb.PbList<$core.String> get movedOutItemIds => $_getList(4);
}

class ShopChange extends $pb.GeneratedMessage {
  factory ShopChange({
    ChangeOperation? operation,
    ShopSnapshot? snapshot,
    $core.String? shopId,
    $fixnum.Int64? version,
  }) {
    final result = ShopChange._();
    if (operation != null) result.operation = operation;
    if (snapshot != null) result.snapshot = snapshot;
    if (shopId != null) result.shopId = shopId;
    if (version != null) result.version = version;
    return result;
  }

  ShopChange._();

  factory ShopChange.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ShopChange()..mergeFromBuffer(data, registry);
  factory ShopChange.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ShopChange()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ShopChange',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'seldon.sync.v1'),
      createEmptyInstance: ShopChange.$_createMessage)
    ..aE<ChangeOperation>(1, _omitFieldNames ? '' : 'operation',
        enumValues: ChangeOperation.values)
    ..aOM<ShopSnapshot>(2, _omitFieldNames ? '' : 'snapshot',
        subBuilder: ShopSnapshot.$_createMessage)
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
  @$core.Deprecated('Use ShopChange() / ShopChange.new instead')
  static ShopChange create() => ShopChange._();
  static $pb.GeneratedMessage $_createMessage() => ShopChange._();
  @$core.override
  ShopChange createEmptyInstance() => ShopChange._();
  @$core.pragma('dart2js:noInline')
  static ShopChange getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ShopChange>(ShopChange.$_createMessage);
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
    $core.int? memberCount,
  }) {
    final result = BasketSnapshot._();
    if (id != null) result.id = id;
    if (name != null) result.name = name;
    if (version != null) result.version = version;
    if (items != null) result.items.addAll(items);
    if (memberCount != null) result.memberCount = memberCount;
    return result;
  }

  BasketSnapshot._();

  factory BasketSnapshot.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      BasketSnapshot()..mergeFromBuffer(data, registry);
  factory BasketSnapshot.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      BasketSnapshot()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'BasketSnapshot',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'seldon.sync.v1'),
      createEmptyInstance: BasketSnapshot.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'id')
    ..aOS(2, _omitFieldNames ? '' : 'name')
    ..aInt64(3, _omitFieldNames ? '' : 'version')
    ..pPM<BasketItemSnapshot>(4, _omitFieldNames ? '' : 'items',
        subBuilder: BasketItemSnapshot.$_createMessage)
    ..aI(5, _omitFieldNames ? '' : 'memberCount')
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
  @$core.Deprecated('Use BasketSnapshot() / BasketSnapshot.new instead')
  static BasketSnapshot create() => BasketSnapshot._();
  static $pb.GeneratedMessage $_createMessage() => BasketSnapshot._();
  @$core.override
  BasketSnapshot createEmptyInstance() => BasketSnapshot._();
  @$core.pragma('dart2js:noInline')
  static BasketSnapshot getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<BasketSnapshot>(
          BasketSnapshot.$_createMessage);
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

  /// How many users the basket is shared with (1 = only you).
  @$pb.TagNumber(5)
  $core.int get memberCount => $_getIZ(4);
  @$pb.TagNumber(5)
  set memberCount($core.int value) => $_setSignedInt32(4, value);
  @$pb.TagNumber(5)
  $core.bool hasMemberCount() => $_has(4);
  @$pb.TagNumber(5)
  void clearMemberCount() => $_clearField(5);
}

class BasketItemSnapshot extends $pb.GeneratedMessage {
  factory BasketItemSnapshot({
    $core.String? id,
    $core.String? canonicalItemId,
    $core.String? name,
    $core.String? amount,
  }) {
    final result = BasketItemSnapshot._();
    if (id != null) result.id = id;
    if (canonicalItemId != null) result.canonicalItemId = canonicalItemId;
    if (name != null) result.name = name;
    if (amount != null) result.amount = amount;
    return result;
  }

  BasketItemSnapshot._();

  factory BasketItemSnapshot.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      BasketItemSnapshot()..mergeFromBuffer(data, registry);
  factory BasketItemSnapshot.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      BasketItemSnapshot()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'BasketItemSnapshot',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'seldon.sync.v1'),
      createEmptyInstance: BasketItemSnapshot.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'id')
    ..aOS(2, _omitFieldNames ? '' : 'canonicalItemId')
    ..aOS(3, _omitFieldNames ? '' : 'name')
    ..aOS(4, _omitFieldNames ? '' : 'amount')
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
  @$core.Deprecated('Use BasketItemSnapshot() / BasketItemSnapshot.new instead')
  static BasketItemSnapshot create() => BasketItemSnapshot._();
  static $pb.GeneratedMessage $_createMessage() => BasketItemSnapshot._();
  @$core.override
  BasketItemSnapshot createEmptyInstance() => BasketItemSnapshot._();
  @$core.pragma('dart2js:noInline')
  static BasketItemSnapshot getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<BasketItemSnapshot>(
          BasketItemSnapshot.$_createMessage);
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

  @$pb.TagNumber(4)
  $core.String get amount => $_getSZ(3);
  @$pb.TagNumber(4)
  set amount($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasAmount() => $_has(3);
  @$pb.TagNumber(4)
  void clearAmount() => $_clearField(4);
}

class ShopSnapshot extends $pb.GeneratedMessage {
  factory ShopSnapshot({
    $core.String? id,
    $core.String? name,
    $fixnum.Int64? version,
    $core.Iterable<$core.String>? orderedCanonicalItemIds,
    $core.int? memberCount,
    ShopLocation? location,
  }) {
    final result = ShopSnapshot._();
    if (id != null) result.id = id;
    if (name != null) result.name = name;
    if (version != null) result.version = version;
    if (orderedCanonicalItemIds != null)
      result.orderedCanonicalItemIds.addAll(orderedCanonicalItemIds);
    if (memberCount != null) result.memberCount = memberCount;
    if (location != null) result.location = location;
    return result;
  }

  ShopSnapshot._();

  factory ShopSnapshot.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ShopSnapshot()..mergeFromBuffer(data, registry);
  factory ShopSnapshot.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ShopSnapshot()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ShopSnapshot',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'seldon.sync.v1'),
      createEmptyInstance: ShopSnapshot.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'id')
    ..aOS(2, _omitFieldNames ? '' : 'name')
    ..aInt64(3, _omitFieldNames ? '' : 'version')
    ..pPS(4, _omitFieldNames ? '' : 'orderedCanonicalItemIds')
    ..aI(5, _omitFieldNames ? '' : 'memberCount')
    ..aOM<ShopLocation>(6, _omitFieldNames ? '' : 'location',
        subBuilder: ShopLocation.$_createMessage)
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
  @$core.Deprecated('Use ShopSnapshot() / ShopSnapshot.new instead')
  static ShopSnapshot create() => ShopSnapshot._();
  static $pb.GeneratedMessage $_createMessage() => ShopSnapshot._();
  @$core.override
  ShopSnapshot createEmptyInstance() => ShopSnapshot._();
  @$core.pragma('dart2js:noInline')
  static ShopSnapshot getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<ShopSnapshot>(
          ShopSnapshot.$_createMessage);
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

  /// How many users the shop is shared with (1 = only you).
  @$pb.TagNumber(5)
  $core.int get memberCount => $_getIZ(4);
  @$pb.TagNumber(5)
  set memberCount($core.int value) => $_setSignedInt32(4, value);
  @$pb.TagNumber(5)
  $core.bool hasMemberCount() => $_has(4);
  @$pb.TagNumber(5)
  void clearMemberCount() => $_clearField(5);

  @$pb.TagNumber(6)
  ShopLocation get location => $_getN(5);
  @$pb.TagNumber(6)
  set location(ShopLocation value) => $_setField(6, value);
  @$pb.TagNumber(6)
  $core.bool hasLocation() => $_has(5);
  @$pb.TagNumber(6)
  void clearLocation() => $_clearField(6);
  @$pb.TagNumber(6)
  ShopLocation ensureLocation() => $_ensure(5);
}

const $core.bool _omitFieldNames =
    $core.bool.fromEnvironment('protobuf.omit_field_names');
const $core.bool _omitMessageNames =
    $core.bool.fromEnvironment('protobuf.omit_message_names');
