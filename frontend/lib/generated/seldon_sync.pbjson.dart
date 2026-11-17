// This is a generated file - do not edit.
//
// Generated from seldon_sync.proto.

// @dart = 3.3

// ignore_for_file: annotate_overrides, camel_case_types, comment_references
// ignore_for_file: constant_identifier_names
// ignore_for_file: curly_braces_in_flow_control_structures
// ignore_for_file: deprecated_member_use_from_same_package, library_prefixes
// ignore_for_file: non_constant_identifier_names, prefer_relative_imports
// ignore_for_file: unused_import

import 'dart:convert' as $convert;
import 'dart:core' as $core;
import 'dart:typed_data' as $typed_data;

@$core.Deprecated('Use commandStatusDescriptor instead')
const CommandStatus$json = {
  '1': 'CommandStatus',
  '2': [
    {'1': 'COMMAND_STATUS_UNSPECIFIED', '2': 0},
    {'1': 'COMMAND_STATUS_ACCEPTED', '2': 1},
    {'1': 'COMMAND_STATUS_REJECTED', '2': 2},
  ],
};

/// Descriptor for `CommandStatus`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List commandStatusDescriptor = $convert.base64Decode(
    'Cg1Db21tYW5kU3RhdHVzEh4KGkNPTU1BTkRfU1RBVFVTX1VOU1BFQ0lGSUVEEAASGwoXQ09NTU'
    'FORF9TVEFUVVNfQUNDRVBURUQQARIbChdDT01NQU5EX1NUQVRVU19SRUpFQ1RFRBAC');

@$core.Deprecated('Use entityTypeDescriptor instead')
const EntityType$json = {
  '1': 'EntityType',
  '2': [
    {'1': 'ENTITY_TYPE_UNSPECIFIED', '2': 0},
    {'1': 'ENTITY_TYPE_BASKET', '2': 1},
    {'1': 'ENTITY_TYPE_SHOP', '2': 2},
  ],
};

/// Descriptor for `EntityType`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List entityTypeDescriptor = $convert.base64Decode(
    'CgpFbnRpdHlUeXBlEhsKF0VOVElUWV9UWVBFX1VOU1BFQ0lGSUVEEAASFgoSRU5USVRZX1RZUE'
    'VfQkFTS0VUEAESFAoQRU5USVRZX1RZUEVfU0hPUBAC');

@$core.Deprecated('Use changeOperationDescriptor instead')
const ChangeOperation$json = {
  '1': 'ChangeOperation',
  '2': [
    {'1': 'CHANGE_OPERATION_UNSPECIFIED', '2': 0},
    {'1': 'CHANGE_OPERATION_UPSERT', '2': 1},
    {'1': 'CHANGE_OPERATION_DELETE', '2': 2},
  ],
};

/// Descriptor for `ChangeOperation`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List changeOperationDescriptor = $convert.base64Decode(
    'Cg9DaGFuZ2VPcGVyYXRpb24SIAocQ0hBTkdFX09QRVJBVElPTl9VTlNQRUNJRklFRBAAEhsKF0'
    'NIQU5HRV9PUEVSQVRJT05fVVBTRVJUEAESGwoXQ0hBTkdFX09QRVJBVElPTl9ERUxFVEUQAg==');

@$core.Deprecated('Use commandEnvelopeDescriptor instead')
const CommandEnvelope$json = {
  '1': 'CommandEnvelope',
  '2': [
    {'1': 'command_id', '3': 1, '4': 1, '5': 9, '10': 'commandId'},
    {'1': 'device_id', '3': 2, '4': 1, '5': 9, '10': 'deviceId'},
    {
      '1': 'client_timestamp_ms',
      '3': 3,
      '4': 1,
      '5': 3,
      '10': 'clientTimestampMs'
    },
    {
      '1': 'create_basket',
      '3': 10,
      '4': 1,
      '5': 11,
      '6': '.seldon.sync.v1.CreateBasket',
      '9': 0,
      '10': 'createBasket'
    },
    {
      '1': 'delete_basket',
      '3': 11,
      '4': 1,
      '5': 11,
      '6': '.seldon.sync.v1.DeleteBasket',
      '9': 0,
      '10': 'deleteBasket'
    },
    {
      '1': 'create_shop',
      '3': 12,
      '4': 1,
      '5': 11,
      '6': '.seldon.sync.v1.CreateShop',
      '9': 0,
      '10': 'createShop'
    },
    {
      '1': 'delete_shop',
      '3': 13,
      '4': 1,
      '5': 11,
      '6': '.seldon.sync.v1.DeleteShop',
      '9': 0,
      '10': 'deleteShop'
    },
    {
      '1': 'add_basket_item',
      '3': 14,
      '4': 1,
      '5': 11,
      '6': '.seldon.sync.v1.AddBasketItem',
      '9': 0,
      '10': 'addBasketItem'
    },
    {
      '1': 'remove_basket_item',
      '3': 15,
      '4': 1,
      '5': 11,
      '6': '.seldon.sync.v1.RemoveBasketItem',
      '9': 0,
      '10': 'removeBasketItem'
    },
    {
      '1': 'consume_basket_item',
      '3': 16,
      '4': 1,
      '5': 11,
      '6': '.seldon.sync.v1.ConsumeBasketItem',
      '9': 0,
      '10': 'consumeBasketItem'
    },
    {
      '1': 'rename_basket',
      '3': 17,
      '4': 1,
      '5': 11,
      '6': '.seldon.sync.v1.RenameBasket',
      '9': 0,
      '10': 'renameBasket'
    },
    {
      '1': 'rename_shop',
      '3': 18,
      '4': 1,
      '5': 11,
      '6': '.seldon.sync.v1.RenameShop',
      '9': 0,
      '10': 'renameShop'
    },
    {
      '1': 'set_basket_item_amount',
      '3': 19,
      '4': 1,
      '5': 11,
      '6': '.seldon.sync.v1.SetBasketItemAmount',
      '9': 0,
      '10': 'setBasketItemAmount'
    },
    {
      '1': 'set_shop_location',
      '3': 20,
      '4': 1,
      '5': 11,
      '6': '.seldon.sync.v1.SetShopLocation',
      '9': 0,
      '10': 'setShopLocation'
    },
    {
      '1': 'move_basket_item',
      '3': 21,
      '4': 1,
      '5': 11,
      '6': '.seldon.sync.v1.MoveBasketItem',
      '9': 0,
      '10': 'moveBasketItem'
    },
  ],
  '8': [
    {'1': 'command'},
  ],
};

/// Descriptor for `CommandEnvelope`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List commandEnvelopeDescriptor = $convert.base64Decode(
    'Cg9Db21tYW5kRW52ZWxvcGUSHQoKY29tbWFuZF9pZBgBIAEoCVIJY29tbWFuZElkEhsKCWRldm'
    'ljZV9pZBgCIAEoCVIIZGV2aWNlSWQSLgoTY2xpZW50X3RpbWVzdGFtcF9tcxgDIAEoA1IRY2xp'
    'ZW50VGltZXN0YW1wTXMSQwoNY3JlYXRlX2Jhc2tldBgKIAEoCzIcLnNlbGRvbi5zeW5jLnYxLk'
    'NyZWF0ZUJhc2tldEgAUgxjcmVhdGVCYXNrZXQSQwoNZGVsZXRlX2Jhc2tldBgLIAEoCzIcLnNl'
    'bGRvbi5zeW5jLnYxLkRlbGV0ZUJhc2tldEgAUgxkZWxldGVCYXNrZXQSPQoLY3JlYXRlX3Nob3'
    'AYDCABKAsyGi5zZWxkb24uc3luYy52MS5DcmVhdGVTaG9wSABSCmNyZWF0ZVNob3ASPQoLZGVs'
    'ZXRlX3Nob3AYDSABKAsyGi5zZWxkb24uc3luYy52MS5EZWxldGVTaG9wSABSCmRlbGV0ZVNob3'
    'ASRwoPYWRkX2Jhc2tldF9pdGVtGA4gASgLMh0uc2VsZG9uLnN5bmMudjEuQWRkQmFza2V0SXRl'
    'bUgAUg1hZGRCYXNrZXRJdGVtElAKEnJlbW92ZV9iYXNrZXRfaXRlbRgPIAEoCzIgLnNlbGRvbi'
    '5zeW5jLnYxLlJlbW92ZUJhc2tldEl0ZW1IAFIQcmVtb3ZlQmFza2V0SXRlbRJTChNjb25zdW1l'
    'X2Jhc2tldF9pdGVtGBAgASgLMiEuc2VsZG9uLnN5bmMudjEuQ29uc3VtZUJhc2tldEl0ZW1IAF'
    'IRY29uc3VtZUJhc2tldEl0ZW0SQwoNcmVuYW1lX2Jhc2tldBgRIAEoCzIcLnNlbGRvbi5zeW5j'
    'LnYxLlJlbmFtZUJhc2tldEgAUgxyZW5hbWVCYXNrZXQSPQoLcmVuYW1lX3Nob3AYEiABKAsyGi'
    '5zZWxkb24uc3luYy52MS5SZW5hbWVTaG9wSABSCnJlbmFtZVNob3ASWgoWc2V0X2Jhc2tldF9p'
    'dGVtX2Ftb3VudBgTIAEoCzIjLnNlbGRvbi5zeW5jLnYxLlNldEJhc2tldEl0ZW1BbW91bnRIAF'
    'ITc2V0QmFza2V0SXRlbUFtb3VudBJNChFzZXRfc2hvcF9sb2NhdGlvbhgUIAEoCzIfLnNlbGRv'
    'bi5zeW5jLnYxLlNldFNob3BMb2NhdGlvbkgAUg9zZXRTaG9wTG9jYXRpb24SSgoQbW92ZV9iYX'
    'NrZXRfaXRlbRgVIAEoCzIeLnNlbGRvbi5zeW5jLnYxLk1vdmVCYXNrZXRJdGVtSABSDm1vdmVC'
    'YXNrZXRJdGVtQgkKB2NvbW1hbmQ=');

@$core.Deprecated('Use createBasketDescriptor instead')
const CreateBasket$json = {
  '1': 'CreateBasket',
  '2': [
    {'1': 'basket_id', '3': 1, '4': 1, '5': 9, '10': 'basketId'},
    {'1': 'name', '3': 2, '4': 1, '5': 9, '10': 'name'},
  ],
};

/// Descriptor for `CreateBasket`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List createBasketDescriptor = $convert.base64Decode(
    'CgxDcmVhdGVCYXNrZXQSGwoJYmFza2V0X2lkGAEgASgJUghiYXNrZXRJZBISCgRuYW1lGAIgAS'
    'gJUgRuYW1l');

@$core.Deprecated('Use deleteBasketDescriptor instead')
const DeleteBasket$json = {
  '1': 'DeleteBasket',
  '2': [
    {'1': 'basket_id', '3': 1, '4': 1, '5': 9, '10': 'basketId'},
    {'1': 'expected_version', '3': 2, '4': 1, '5': 3, '10': 'expectedVersion'},
  ],
};

/// Descriptor for `DeleteBasket`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List deleteBasketDescriptor = $convert.base64Decode(
    'CgxEZWxldGVCYXNrZXQSGwoJYmFza2V0X2lkGAEgASgJUghiYXNrZXRJZBIpChBleHBlY3RlZF'
    '92ZXJzaW9uGAIgASgDUg9leHBlY3RlZFZlcnNpb24=');

@$core.Deprecated('Use renameBasketDescriptor instead')
const RenameBasket$json = {
  '1': 'RenameBasket',
  '2': [
    {'1': 'basket_id', '3': 1, '4': 1, '5': 9, '10': 'basketId'},
    {'1': 'name', '3': 2, '4': 1, '5': 9, '10': 'name'},
    {'1': 'expected_version', '3': 3, '4': 1, '5': 3, '10': 'expectedVersion'},
  ],
};

/// Descriptor for `RenameBasket`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List renameBasketDescriptor = $convert.base64Decode(
    'CgxSZW5hbWVCYXNrZXQSGwoJYmFza2V0X2lkGAEgASgJUghiYXNrZXRJZBISCgRuYW1lGAIgAS'
    'gJUgRuYW1lEikKEGV4cGVjdGVkX3ZlcnNpb24YAyABKANSD2V4cGVjdGVkVmVyc2lvbg==');

@$core.Deprecated('Use createShopDescriptor instead')
const CreateShop$json = {
  '1': 'CreateShop',
  '2': [
    {'1': 'shop_id', '3': 1, '4': 1, '5': 9, '10': 'shopId'},
    {'1': 'name', '3': 2, '4': 1, '5': 9, '10': 'name'},
  ],
};

/// Descriptor for `CreateShop`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List createShopDescriptor = $convert.base64Decode(
    'CgpDcmVhdGVTaG9wEhcKB3Nob3BfaWQYASABKAlSBnNob3BJZBISCgRuYW1lGAIgASgJUgRuYW'
    '1l');

@$core.Deprecated('Use deleteShopDescriptor instead')
const DeleteShop$json = {
  '1': 'DeleteShop',
  '2': [
    {'1': 'shop_id', '3': 1, '4': 1, '5': 9, '10': 'shopId'},
    {'1': 'expected_version', '3': 2, '4': 1, '5': 3, '10': 'expectedVersion'},
  ],
};

/// Descriptor for `DeleteShop`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List deleteShopDescriptor = $convert.base64Decode(
    'CgpEZWxldGVTaG9wEhcKB3Nob3BfaWQYASABKAlSBnNob3BJZBIpChBleHBlY3RlZF92ZXJzaW'
    '9uGAIgASgDUg9leHBlY3RlZFZlcnNpb24=');

@$core.Deprecated('Use renameShopDescriptor instead')
const RenameShop$json = {
  '1': 'RenameShop',
  '2': [
    {'1': 'shop_id', '3': 1, '4': 1, '5': 9, '10': 'shopId'},
    {'1': 'name', '3': 2, '4': 1, '5': 9, '10': 'name'},
    {'1': 'expected_version', '3': 3, '4': 1, '5': 3, '10': 'expectedVersion'},
  ],
};

/// Descriptor for `RenameShop`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List renameShopDescriptor = $convert.base64Decode(
    'CgpSZW5hbWVTaG9wEhcKB3Nob3BfaWQYASABKAlSBnNob3BJZBISCgRuYW1lGAIgASgJUgRuYW'
    '1lEikKEGV4cGVjdGVkX3ZlcnNpb24YAyABKANSD2V4cGVjdGVkVmVyc2lvbg==');

@$core.Deprecated('Use shopLocationDescriptor instead')
const ShopLocation$json = {
  '1': 'ShopLocation',
  '2': [
    {'1': 'latitude', '3': 1, '4': 1, '5': 1, '10': 'latitude'},
    {'1': 'longitude', '3': 2, '4': 1, '5': 1, '10': 'longitude'},
  ],
};

/// Descriptor for `ShopLocation`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List shopLocationDescriptor = $convert.base64Decode(
    'CgxTaG9wTG9jYXRpb24SGgoIbGF0aXR1ZGUYASABKAFSCGxhdGl0dWRlEhwKCWxvbmdpdHVkZR'
    'gCIAEoAVIJbG9uZ2l0dWRl');

@$core.Deprecated('Use setShopLocationDescriptor instead')
const SetShopLocation$json = {
  '1': 'SetShopLocation',
  '2': [
    {'1': 'shop_id', '3': 1, '4': 1, '5': 9, '10': 'shopId'},
    {
      '1': 'location',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.seldon.sync.v1.ShopLocation',
      '10': 'location'
    },
    {'1': 'expected_version', '3': 3, '4': 1, '5': 3, '10': 'expectedVersion'},
  ],
};

/// Descriptor for `SetShopLocation`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List setShopLocationDescriptor = $convert.base64Decode(
    'Cg9TZXRTaG9wTG9jYXRpb24SFwoHc2hvcF9pZBgBIAEoCVIGc2hvcElkEjgKCGxvY2F0aW9uGA'
    'IgASgLMhwuc2VsZG9uLnN5bmMudjEuU2hvcExvY2F0aW9uUghsb2NhdGlvbhIpChBleHBlY3Rl'
    'ZF92ZXJzaW9uGAMgASgDUg9leHBlY3RlZFZlcnNpb24=');

@$core.Deprecated('Use addBasketItemDescriptor instead')
const AddBasketItem$json = {
  '1': 'AddBasketItem',
  '2': [
    {'1': 'basket_id', '3': 1, '4': 1, '5': 9, '10': 'basketId'},
    {'1': 'basket_item_id', '3': 2, '4': 1, '5': 9, '10': 'basketItemId'},
    {'1': 'item_name', '3': 3, '4': 1, '5': 9, '10': 'itemName'},
    {
      '1': 'expected_basket_version',
      '3': 4,
      '4': 1,
      '5': 3,
      '10': 'expectedBasketVersion'
    },
    {'1': 'amount', '3': 5, '4': 1, '5': 9, '10': 'amount'},
  ],
};

/// Descriptor for `AddBasketItem`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List addBasketItemDescriptor = $convert.base64Decode(
    'Cg1BZGRCYXNrZXRJdGVtEhsKCWJhc2tldF9pZBgBIAEoCVIIYmFza2V0SWQSJAoOYmFza2V0X2'
    'l0ZW1faWQYAiABKAlSDGJhc2tldEl0ZW1JZBIbCglpdGVtX25hbWUYAyABKAlSCGl0ZW1OYW1l'
    'EjYKF2V4cGVjdGVkX2Jhc2tldF92ZXJzaW9uGAQgASgDUhVleHBlY3RlZEJhc2tldFZlcnNpb2'
    '4SFgoGYW1vdW50GAUgASgJUgZhbW91bnQ=');

@$core.Deprecated('Use setBasketItemAmountDescriptor instead')
const SetBasketItemAmount$json = {
  '1': 'SetBasketItemAmount',
  '2': [
    {'1': 'basket_id', '3': 1, '4': 1, '5': 9, '10': 'basketId'},
    {'1': 'basket_item_id', '3': 2, '4': 1, '5': 9, '10': 'basketItemId'},
    {'1': 'amount', '3': 3, '4': 1, '5': 9, '10': 'amount'},
    {
      '1': 'expected_basket_version',
      '3': 4,
      '4': 1,
      '5': 3,
      '10': 'expectedBasketVersion'
    },
  ],
};

/// Descriptor for `SetBasketItemAmount`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List setBasketItemAmountDescriptor = $convert.base64Decode(
    'ChNTZXRCYXNrZXRJdGVtQW1vdW50EhsKCWJhc2tldF9pZBgBIAEoCVIIYmFza2V0SWQSJAoOYm'
    'Fza2V0X2l0ZW1faWQYAiABKAlSDGJhc2tldEl0ZW1JZBIWCgZhbW91bnQYAyABKAlSBmFtb3Vu'
    'dBI2ChdleHBlY3RlZF9iYXNrZXRfdmVyc2lvbhgEIAEoA1IVZXhwZWN0ZWRCYXNrZXRWZXJzaW'
    '9u');

@$core.Deprecated('Use removeBasketItemDescriptor instead')
const RemoveBasketItem$json = {
  '1': 'RemoveBasketItem',
  '2': [
    {'1': 'basket_id', '3': 1, '4': 1, '5': 9, '10': 'basketId'},
    {'1': 'basket_item_id', '3': 2, '4': 1, '5': 9, '10': 'basketItemId'},
    {
      '1': 'expected_basket_version',
      '3': 3,
      '4': 1,
      '5': 3,
      '10': 'expectedBasketVersion'
    },
  ],
};

/// Descriptor for `RemoveBasketItem`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List removeBasketItemDescriptor = $convert.base64Decode(
    'ChBSZW1vdmVCYXNrZXRJdGVtEhsKCWJhc2tldF9pZBgBIAEoCVIIYmFza2V0SWQSJAoOYmFza2'
    'V0X2l0ZW1faWQYAiABKAlSDGJhc2tldEl0ZW1JZBI2ChdleHBlY3RlZF9iYXNrZXRfdmVyc2lv'
    'bhgDIAEoA1IVZXhwZWN0ZWRCYXNrZXRWZXJzaW9u');

@$core.Deprecated('Use moveBasketItemDescriptor instead')
const MoveBasketItem$json = {
  '1': 'MoveBasketItem',
  '2': [
    {'1': 'source_basket_id', '3': 1, '4': 1, '5': 9, '10': 'sourceBasketId'},
    {'1': 'basket_item_id', '3': 2, '4': 1, '5': 9, '10': 'basketItemId'},
    {
      '1': 'expected_source_version',
      '3': 3,
      '4': 1,
      '5': 3,
      '10': 'expectedSourceVersion'
    },
    {'1': 'target_basket_id', '3': 4, '4': 1, '5': 9, '10': 'targetBasketId'},
    {
      '1': 'target_basket_item_id',
      '3': 5,
      '4': 1,
      '5': 9,
      '10': 'targetBasketItemId'
    },
    {
      '1': 'expected_target_version',
      '3': 6,
      '4': 1,
      '5': 3,
      '10': 'expectedTargetVersion'
    },
  ],
};

/// Descriptor for `MoveBasketItem`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List moveBasketItemDescriptor = $convert.base64Decode(
    'Cg5Nb3ZlQmFza2V0SXRlbRIoChBzb3VyY2VfYmFza2V0X2lkGAEgASgJUg5zb3VyY2VCYXNrZX'
    'RJZBIkCg5iYXNrZXRfaXRlbV9pZBgCIAEoCVIMYmFza2V0SXRlbUlkEjYKF2V4cGVjdGVkX3Nv'
    'dXJjZV92ZXJzaW9uGAMgASgDUhVleHBlY3RlZFNvdXJjZVZlcnNpb24SKAoQdGFyZ2V0X2Jhc2'
    'tldF9pZBgEIAEoCVIOdGFyZ2V0QmFza2V0SWQSMQoVdGFyZ2V0X2Jhc2tldF9pdGVtX2lkGAUg'
    'ASgJUhJ0YXJnZXRCYXNrZXRJdGVtSWQSNgoXZXhwZWN0ZWRfdGFyZ2V0X3ZlcnNpb24YBiABKA'
    'NSFWV4cGVjdGVkVGFyZ2V0VmVyc2lvbg==');

@$core.Deprecated('Use consumeBasketItemDescriptor instead')
const ConsumeBasketItem$json = {
  '1': 'ConsumeBasketItem',
  '2': [
    {'1': 'basket_id', '3': 1, '4': 1, '5': 9, '10': 'basketId'},
    {'1': 'basket_item_id', '3': 2, '4': 1, '5': 9, '10': 'basketItemId'},
    {'1': 'shop_id', '3': 3, '4': 1, '5': 9, '10': 'shopId'},
    {
      '1': 'expected_basket_version',
      '3': 4,
      '4': 1,
      '5': 3,
      '10': 'expectedBasketVersion'
    },
  ],
};

/// Descriptor for `ConsumeBasketItem`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List consumeBasketItemDescriptor = $convert.base64Decode(
    'ChFDb25zdW1lQmFza2V0SXRlbRIbCgliYXNrZXRfaWQYASABKAlSCGJhc2tldElkEiQKDmJhc2'
    'tldF9pdGVtX2lkGAIgASgJUgxiYXNrZXRJdGVtSWQSFwoHc2hvcF9pZBgDIAEoCVIGc2hvcElk'
    'EjYKF2V4cGVjdGVkX2Jhc2tldF92ZXJzaW9uGAQgASgDUhVleHBlY3RlZEJhc2tldFZlcnNpb2'
    '4=');

@$core.Deprecated('Use commandResultDescriptor instead')
const CommandResult$json = {
  '1': 'CommandResult',
  '2': [
    {'1': 'command_id', '3': 1, '4': 1, '5': 9, '10': 'commandId'},
    {
      '1': 'status',
      '3': 2,
      '4': 1,
      '5': 14,
      '6': '.seldon.sync.v1.CommandStatus',
      '10': 'status'
    },
    {'1': 'rejection_code', '3': 3, '4': 1, '5': 9, '10': 'rejectionCode'},
    {
      '1': 'rejection_message',
      '3': 4,
      '4': 1,
      '5': 9,
      '10': 'rejectionMessage'
    },
  ],
};

/// Descriptor for `CommandResult`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List commandResultDescriptor = $convert.base64Decode(
    'Cg1Db21tYW5kUmVzdWx0Eh0KCmNvbW1hbmRfaWQYASABKAlSCWNvbW1hbmRJZBI1CgZzdGF0dX'
    'MYAiABKA4yHS5zZWxkb24uc3luYy52MS5Db21tYW5kU3RhdHVzUgZzdGF0dXMSJQoOcmVqZWN0'
    'aW9uX2NvZGUYAyABKAlSDXJlamVjdGlvbkNvZGUSKwoRcmVqZWN0aW9uX21lc3NhZ2UYBCABKA'
    'lSEHJlamVjdGlvbk1lc3NhZ2U=');

@$core.Deprecated('Use pushCommandsRequestDescriptor instead')
const PushCommandsRequest$json = {
  '1': 'PushCommandsRequest',
  '2': [
    {
      '1': 'commands',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.seldon.sync.v1.CommandEnvelope',
      '10': 'commands'
    },
  ],
};

/// Descriptor for `PushCommandsRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List pushCommandsRequestDescriptor = $convert.base64Decode(
    'ChNQdXNoQ29tbWFuZHNSZXF1ZXN0EjsKCGNvbW1hbmRzGAEgAygLMh8uc2VsZG9uLnN5bmMudj'
    'EuQ29tbWFuZEVudmVsb3BlUghjb21tYW5kcw==');

@$core.Deprecated('Use pushCommandsResponseDescriptor instead')
const PushCommandsResponse$json = {
  '1': 'PushCommandsResponse',
  '2': [
    {
      '1': 'results',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.seldon.sync.v1.CommandResult',
      '10': 'results'
    },
  ],
};

/// Descriptor for `PushCommandsResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List pushCommandsResponseDescriptor = $convert.base64Decode(
    'ChRQdXNoQ29tbWFuZHNSZXNwb25zZRI3CgdyZXN1bHRzGAEgAygLMh0uc2VsZG9uLnN5bmMudj'
    'EuQ29tbWFuZFJlc3VsdFIHcmVzdWx0cw==');

@$core.Deprecated('Use pullChangesRequestDescriptor instead')
const PullChangesRequest$json = {
  '1': 'PullChangesRequest',
  '2': [
    {'1': 'after_cursor', '3': 1, '4': 1, '5': 3, '10': 'afterCursor'},
    {'1': 'limit', '3': 2, '4': 1, '5': 13, '10': 'limit'},
  ],
};

/// Descriptor for `PullChangesRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List pullChangesRequestDescriptor = $convert.base64Decode(
    'ChJQdWxsQ2hhbmdlc1JlcXVlc3QSIQoMYWZ0ZXJfY3Vyc29yGAEgASgDUgthZnRlckN1cnNvch'
    'IUCgVsaW1pdBgCIAEoDVIFbGltaXQ=');

@$core.Deprecated('Use pullChangesResponseDescriptor instead')
const PullChangesResponse$json = {
  '1': 'PullChangesResponse',
  '2': [
    {
      '1': 'changes',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.seldon.sync.v1.ChangeEnvelope',
      '10': 'changes'
    },
    {'1': 'next_cursor', '3': 2, '4': 1, '5': 3, '10': 'nextCursor'},
    {'1': 'has_more', '3': 3, '4': 1, '5': 8, '10': 'hasMore'},
    {
      '1': 'live_entities',
      '3': 4,
      '4': 1,
      '5': 11,
      '6': '.seldon.sync.v1.LiveEntities',
      '10': 'liveEntities'
    },
  ],
};

/// Descriptor for `PullChangesResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List pullChangesResponseDescriptor = $convert.base64Decode(
    'ChNQdWxsQ2hhbmdlc1Jlc3BvbnNlEjgKB2NoYW5nZXMYASADKAsyHi5zZWxkb24uc3luYy52MS'
    '5DaGFuZ2VFbnZlbG9wZVIHY2hhbmdlcxIfCgtuZXh0X2N1cnNvchgCIAEoA1IKbmV4dEN1cnNv'
    'chIZCghoYXNfbW9yZRgDIAEoCFIHaGFzTW9yZRJBCg1saXZlX2VudGl0aWVzGAQgASgLMhwuc2'
    'VsZG9uLnN5bmMudjEuTGl2ZUVudGl0aWVzUgxsaXZlRW50aXRpZXM=');

@$core.Deprecated('Use liveEntitiesDescriptor instead')
const LiveEntities$json = {
  '1': 'LiveEntities',
  '2': [
    {
      '1': 'entities',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.seldon.sync.v1.LiveEntity',
      '10': 'entities'
    },
  ],
};

/// Descriptor for `LiveEntities`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List liveEntitiesDescriptor = $convert.base64Decode(
    'CgxMaXZlRW50aXRpZXMSNgoIZW50aXRpZXMYASADKAsyGi5zZWxkb24uc3luYy52MS5MaXZlRW'
    '50aXR5UghlbnRpdGllcw==');

@$core.Deprecated('Use liveEntityDescriptor instead')
const LiveEntity$json = {
  '1': 'LiveEntity',
  '2': [
    {
      '1': 'entity_type',
      '3': 1,
      '4': 1,
      '5': 14,
      '6': '.seldon.sync.v1.EntityType',
      '10': 'entityType'
    },
    {'1': 'id', '3': 2, '4': 1, '5': 9, '10': 'id'},
    {'1': 'version', '3': 3, '4': 1, '5': 3, '10': 'version'},
    {'1': 'member_count', '3': 4, '4': 1, '5': 5, '10': 'memberCount'},
  ],
};

/// Descriptor for `LiveEntity`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List liveEntityDescriptor = $convert.base64Decode(
    'CgpMaXZlRW50aXR5EjsKC2VudGl0eV90eXBlGAEgASgOMhouc2VsZG9uLnN5bmMudjEuRW50aX'
    'R5VHlwZVIKZW50aXR5VHlwZRIOCgJpZBgCIAEoCVICaWQSGAoHdmVyc2lvbhgDIAEoA1IHdmVy'
    'c2lvbhIhCgxtZW1iZXJfY291bnQYBCABKAVSC21lbWJlckNvdW50');

@$core.Deprecated('Use syncStateResponseDescriptor instead')
const SyncStateResponse$json = {
  '1': 'SyncStateResponse',
  '2': [
    {
      '1': 'baskets',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.seldon.sync.v1.BasketSnapshot',
      '10': 'baskets'
    },
    {
      '1': 'shops',
      '3': 2,
      '4': 3,
      '5': 11,
      '6': '.seldon.sync.v1.ShopSnapshot',
      '10': 'shops'
    },
    {'1': 'cursor', '3': 3, '4': 1, '5': 3, '10': 'cursor'},
  ],
};

/// Descriptor for `SyncStateResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List syncStateResponseDescriptor = $convert.base64Decode(
    'ChFTeW5jU3RhdGVSZXNwb25zZRI4CgdiYXNrZXRzGAEgAygLMh4uc2VsZG9uLnN5bmMudjEuQm'
    'Fza2V0U25hcHNob3RSB2Jhc2tldHMSMgoFc2hvcHMYAiADKAsyHC5zZWxkb24uc3luYy52MS5T'
    'aG9wU25hcHNob3RSBXNob3BzEhYKBmN1cnNvchgDIAEoA1IGY3Vyc29y');

@$core.Deprecated('Use changeEnvelopeDescriptor instead')
const ChangeEnvelope$json = {
  '1': 'ChangeEnvelope',
  '2': [
    {'1': 'cursor', '3': 1, '4': 1, '5': 3, '10': 'cursor'},
    {'1': 'command_id', '3': 2, '4': 1, '5': 9, '10': 'commandId'},
    {'1': 'created_at_ms', '3': 3, '4': 1, '5': 3, '10': 'createdAtMs'},
    {
      '1': 'basket',
      '3': 10,
      '4': 1,
      '5': 11,
      '6': '.seldon.sync.v1.BasketChange',
      '9': 0,
      '10': 'basket'
    },
    {
      '1': 'shop',
      '3': 11,
      '4': 1,
      '5': 11,
      '6': '.seldon.sync.v1.ShopChange',
      '9': 0,
      '10': 'shop'
    },
  ],
  '8': [
    {'1': 'change'},
  ],
};

/// Descriptor for `ChangeEnvelope`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List changeEnvelopeDescriptor = $convert.base64Decode(
    'Cg5DaGFuZ2VFbnZlbG9wZRIWCgZjdXJzb3IYASABKANSBmN1cnNvchIdCgpjb21tYW5kX2lkGA'
    'IgASgJUgljb21tYW5kSWQSIgoNY3JlYXRlZF9hdF9tcxgDIAEoA1ILY3JlYXRlZEF0TXMSNgoG'
    'YmFza2V0GAogASgLMhwuc2VsZG9uLnN5bmMudjEuQmFza2V0Q2hhbmdlSABSBmJhc2tldBIwCg'
    'RzaG9wGAsgASgLMhouc2VsZG9uLnN5bmMudjEuU2hvcENoYW5nZUgAUgRzaG9wQggKBmNoYW5n'
    'ZQ==');

@$core.Deprecated('Use basketChangeDescriptor instead')
const BasketChange$json = {
  '1': 'BasketChange',
  '2': [
    {
      '1': 'operation',
      '3': 1,
      '4': 1,
      '5': 14,
      '6': '.seldon.sync.v1.ChangeOperation',
      '10': 'operation'
    },
    {
      '1': 'snapshot',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.seldon.sync.v1.BasketSnapshot',
      '10': 'snapshot'
    },
    {'1': 'basket_id', '3': 3, '4': 1, '5': 9, '10': 'basketId'},
    {'1': 'version', '3': 4, '4': 1, '5': 3, '10': 'version'},
    {
      '1': 'moved_out_item_ids',
      '3': 5,
      '4': 3,
      '5': 9,
      '10': 'movedOutItemIds'
    },
  ],
};

/// Descriptor for `BasketChange`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List basketChangeDescriptor = $convert.base64Decode(
    'CgxCYXNrZXRDaGFuZ2USPQoJb3BlcmF0aW9uGAEgASgOMh8uc2VsZG9uLnN5bmMudjEuQ2hhbm'
    'dlT3BlcmF0aW9uUglvcGVyYXRpb24SOgoIc25hcHNob3QYAiABKAsyHi5zZWxkb24uc3luYy52'
    'MS5CYXNrZXRTbmFwc2hvdFIIc25hcHNob3QSGwoJYmFza2V0X2lkGAMgASgJUghiYXNrZXRJZB'
    'IYCgd2ZXJzaW9uGAQgASgDUgd2ZXJzaW9uEisKEm1vdmVkX291dF9pdGVtX2lkcxgFIAMoCVIP'
    'bW92ZWRPdXRJdGVtSWRz');

@$core.Deprecated('Use shopChangeDescriptor instead')
const ShopChange$json = {
  '1': 'ShopChange',
  '2': [
    {
      '1': 'operation',
      '3': 1,
      '4': 1,
      '5': 14,
      '6': '.seldon.sync.v1.ChangeOperation',
      '10': 'operation'
    },
    {
      '1': 'snapshot',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.seldon.sync.v1.ShopSnapshot',
      '10': 'snapshot'
    },
    {'1': 'shop_id', '3': 3, '4': 1, '5': 9, '10': 'shopId'},
    {'1': 'version', '3': 4, '4': 1, '5': 3, '10': 'version'},
  ],
};

/// Descriptor for `ShopChange`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List shopChangeDescriptor = $convert.base64Decode(
    'CgpTaG9wQ2hhbmdlEj0KCW9wZXJhdGlvbhgBIAEoDjIfLnNlbGRvbi5zeW5jLnYxLkNoYW5nZU'
    '9wZXJhdGlvblIJb3BlcmF0aW9uEjgKCHNuYXBzaG90GAIgASgLMhwuc2VsZG9uLnN5bmMudjEu'
    'U2hvcFNuYXBzaG90UghzbmFwc2hvdBIXCgdzaG9wX2lkGAMgASgJUgZzaG9wSWQSGAoHdmVyc2'
    'lvbhgEIAEoA1IHdmVyc2lvbg==');

@$core.Deprecated('Use basketSnapshotDescriptor instead')
const BasketSnapshot$json = {
  '1': 'BasketSnapshot',
  '2': [
    {'1': 'id', '3': 1, '4': 1, '5': 9, '10': 'id'},
    {'1': 'name', '3': 2, '4': 1, '5': 9, '10': 'name'},
    {'1': 'version', '3': 3, '4': 1, '5': 3, '10': 'version'},
    {
      '1': 'items',
      '3': 4,
      '4': 3,
      '5': 11,
      '6': '.seldon.sync.v1.BasketItemSnapshot',
      '10': 'items'
    },
    {'1': 'member_count', '3': 5, '4': 1, '5': 5, '10': 'memberCount'},
  ],
};

/// Descriptor for `BasketSnapshot`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List basketSnapshotDescriptor = $convert.base64Decode(
    'Cg5CYXNrZXRTbmFwc2hvdBIOCgJpZBgBIAEoCVICaWQSEgoEbmFtZRgCIAEoCVIEbmFtZRIYCg'
    'd2ZXJzaW9uGAMgASgDUgd2ZXJzaW9uEjgKBWl0ZW1zGAQgAygLMiIuc2VsZG9uLnN5bmMudjEu'
    'QmFza2V0SXRlbVNuYXBzaG90UgVpdGVtcxIhCgxtZW1iZXJfY291bnQYBSABKAVSC21lbWJlck'
    'NvdW50');

@$core.Deprecated('Use basketItemSnapshotDescriptor instead')
const BasketItemSnapshot$json = {
  '1': 'BasketItemSnapshot',
  '2': [
    {'1': 'id', '3': 1, '4': 1, '5': 9, '10': 'id'},
    {'1': 'canonical_item_id', '3': 2, '4': 1, '5': 9, '10': 'canonicalItemId'},
    {'1': 'name', '3': 3, '4': 1, '5': 9, '10': 'name'},
    {'1': 'amount', '3': 4, '4': 1, '5': 9, '10': 'amount'},
  ],
};

/// Descriptor for `BasketItemSnapshot`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List basketItemSnapshotDescriptor = $convert.base64Decode(
    'ChJCYXNrZXRJdGVtU25hcHNob3QSDgoCaWQYASABKAlSAmlkEioKEWNhbm9uaWNhbF9pdGVtX2'
    'lkGAIgASgJUg9jYW5vbmljYWxJdGVtSWQSEgoEbmFtZRgDIAEoCVIEbmFtZRIWCgZhbW91bnQY'
    'BCABKAlSBmFtb3VudA==');

@$core.Deprecated('Use shopSnapshotDescriptor instead')
const ShopSnapshot$json = {
  '1': 'ShopSnapshot',
  '2': [
    {'1': 'id', '3': 1, '4': 1, '5': 9, '10': 'id'},
    {'1': 'name', '3': 2, '4': 1, '5': 9, '10': 'name'},
    {'1': 'version', '3': 3, '4': 1, '5': 3, '10': 'version'},
    {
      '1': 'ordered_canonical_item_ids',
      '3': 4,
      '4': 3,
      '5': 9,
      '10': 'orderedCanonicalItemIds'
    },
    {'1': 'member_count', '3': 5, '4': 1, '5': 5, '10': 'memberCount'},
    {
      '1': 'location',
      '3': 6,
      '4': 1,
      '5': 11,
      '6': '.seldon.sync.v1.ShopLocation',
      '10': 'location'
    },
  ],
};

/// Descriptor for `ShopSnapshot`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List shopSnapshotDescriptor = $convert.base64Decode(
    'CgxTaG9wU25hcHNob3QSDgoCaWQYASABKAlSAmlkEhIKBG5hbWUYAiABKAlSBG5hbWUSGAoHdm'
    'Vyc2lvbhgDIAEoA1IHdmVyc2lvbhI7ChpvcmRlcmVkX2Nhbm9uaWNhbF9pdGVtX2lkcxgEIAMo'
    'CVIXb3JkZXJlZENhbm9uaWNhbEl0ZW1JZHMSIQoMbWVtYmVyX2NvdW50GAUgASgFUgttZW1iZX'
    'JDb3VudBI4Cghsb2NhdGlvbhgGIAEoCzIcLnNlbGRvbi5zeW5jLnYxLlNob3BMb2NhdGlvblII'
    'bG9jYXRpb24=');
