// This is a generated file - do not edit.
//
// Generated from shopping_sync.proto.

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
      '6': '.shopping.sync.v1.CreateBasket',
      '9': 0,
      '10': 'createBasket'
    },
    {
      '1': 'delete_basket',
      '3': 11,
      '4': 1,
      '5': 11,
      '6': '.shopping.sync.v1.DeleteBasket',
      '9': 0,
      '10': 'deleteBasket'
    },
    {
      '1': 'create_shop',
      '3': 12,
      '4': 1,
      '5': 11,
      '6': '.shopping.sync.v1.CreateShop',
      '9': 0,
      '10': 'createShop'
    },
    {
      '1': 'delete_shop',
      '3': 13,
      '4': 1,
      '5': 11,
      '6': '.shopping.sync.v1.DeleteShop',
      '9': 0,
      '10': 'deleteShop'
    },
    {
      '1': 'add_basket_item',
      '3': 14,
      '4': 1,
      '5': 11,
      '6': '.shopping.sync.v1.AddBasketItem',
      '9': 0,
      '10': 'addBasketItem'
    },
    {
      '1': 'remove_basket_item',
      '3': 15,
      '4': 1,
      '5': 11,
      '6': '.shopping.sync.v1.RemoveBasketItem',
      '9': 0,
      '10': 'removeBasketItem'
    },
    {
      '1': 'consume_basket_item',
      '3': 16,
      '4': 1,
      '5': 11,
      '6': '.shopping.sync.v1.ConsumeBasketItem',
      '9': 0,
      '10': 'consumeBasketItem'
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
    'ZW50VGltZXN0YW1wTXMSRQoNY3JlYXRlX2Jhc2tldBgKIAEoCzIeLnNob3BwaW5nLnN5bmMudj'
    'EuQ3JlYXRlQmFza2V0SABSDGNyZWF0ZUJhc2tldBJFCg1kZWxldGVfYmFza2V0GAsgASgLMh4u'
    'c2hvcHBpbmcuc3luYy52MS5EZWxldGVCYXNrZXRIAFIMZGVsZXRlQmFza2V0Ej8KC2NyZWF0ZV'
    '9zaG9wGAwgASgLMhwuc2hvcHBpbmcuc3luYy52MS5DcmVhdGVTaG9wSABSCmNyZWF0ZVNob3AS'
    'PwoLZGVsZXRlX3Nob3AYDSABKAsyHC5zaG9wcGluZy5zeW5jLnYxLkRlbGV0ZVNob3BIAFIKZG'
    'VsZXRlU2hvcBJJCg9hZGRfYmFza2V0X2l0ZW0YDiABKAsyHy5zaG9wcGluZy5zeW5jLnYxLkFk'
    'ZEJhc2tldEl0ZW1IAFINYWRkQmFza2V0SXRlbRJSChJyZW1vdmVfYmFza2V0X2l0ZW0YDyABKA'
    'syIi5zaG9wcGluZy5zeW5jLnYxLlJlbW92ZUJhc2tldEl0ZW1IAFIQcmVtb3ZlQmFza2V0SXRl'
    'bRJVChNjb25zdW1lX2Jhc2tldF9pdGVtGBAgASgLMiMuc2hvcHBpbmcuc3luYy52MS5Db25zdW'
    '1lQmFza2V0SXRlbUgAUhFjb25zdW1lQmFza2V0SXRlbUIJCgdjb21tYW5k');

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
  ],
};

/// Descriptor for `AddBasketItem`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List addBasketItemDescriptor = $convert.base64Decode(
    'Cg1BZGRCYXNrZXRJdGVtEhsKCWJhc2tldF9pZBgBIAEoCVIIYmFza2V0SWQSJAoOYmFza2V0X2'
    'l0ZW1faWQYAiABKAlSDGJhc2tldEl0ZW1JZBIbCglpdGVtX25hbWUYAyABKAlSCGl0ZW1OYW1l'
    'EjYKF2V4cGVjdGVkX2Jhc2tldF92ZXJzaW9uGAQgASgDUhVleHBlY3RlZEJhc2tldFZlcnNpb2'
    '4=');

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
      '6': '.shopping.sync.v1.CommandStatus',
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
    'Cg1Db21tYW5kUmVzdWx0Eh0KCmNvbW1hbmRfaWQYASABKAlSCWNvbW1hbmRJZBI3CgZzdGF0dX'
    'MYAiABKA4yHy5zaG9wcGluZy5zeW5jLnYxLkNvbW1hbmRTdGF0dXNSBnN0YXR1cxIlCg5yZWpl'
    'Y3Rpb25fY29kZRgDIAEoCVINcmVqZWN0aW9uQ29kZRIrChFyZWplY3Rpb25fbWVzc2FnZRgEIA'
    'EoCVIQcmVqZWN0aW9uTWVzc2FnZQ==');

@$core.Deprecated('Use pushCommandsRequestDescriptor instead')
const PushCommandsRequest$json = {
  '1': 'PushCommandsRequest',
  '2': [
    {
      '1': 'commands',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.shopping.sync.v1.CommandEnvelope',
      '10': 'commands'
    },
  ],
};

/// Descriptor for `PushCommandsRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List pushCommandsRequestDescriptor = $convert.base64Decode(
    'ChNQdXNoQ29tbWFuZHNSZXF1ZXN0Ej0KCGNvbW1hbmRzGAEgAygLMiEuc2hvcHBpbmcuc3luYy'
    '52MS5Db21tYW5kRW52ZWxvcGVSCGNvbW1hbmRz');

@$core.Deprecated('Use pushCommandsResponseDescriptor instead')
const PushCommandsResponse$json = {
  '1': 'PushCommandsResponse',
  '2': [
    {
      '1': 'results',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.shopping.sync.v1.CommandResult',
      '10': 'results'
    },
  ],
};

/// Descriptor for `PushCommandsResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List pushCommandsResponseDescriptor = $convert.base64Decode(
    'ChRQdXNoQ29tbWFuZHNSZXNwb25zZRI5CgdyZXN1bHRzGAEgAygLMh8uc2hvcHBpbmcuc3luYy'
    '52MS5Db21tYW5kUmVzdWx0UgdyZXN1bHRz');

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
      '6': '.shopping.sync.v1.ChangeEnvelope',
      '10': 'changes'
    },
    {'1': 'next_cursor', '3': 2, '4': 1, '5': 3, '10': 'nextCursor'},
    {'1': 'has_more', '3': 3, '4': 1, '5': 8, '10': 'hasMore'},
  ],
};

/// Descriptor for `PullChangesResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List pullChangesResponseDescriptor = $convert.base64Decode(
    'ChNQdWxsQ2hhbmdlc1Jlc3BvbnNlEjoKB2NoYW5nZXMYASADKAsyIC5zaG9wcGluZy5zeW5jLn'
    'YxLkNoYW5nZUVudmVsb3BlUgdjaGFuZ2VzEh8KC25leHRfY3Vyc29yGAIgASgDUgpuZXh0Q3Vy'
    'c29yEhkKCGhhc19tb3JlGAMgASgIUgdoYXNNb3Jl');

@$core.Deprecated('Use changeEnvelopeDescriptor instead')
const ChangeEnvelope$json = {
  '1': 'ChangeEnvelope',
  '2': [
    {'1': 'cursor', '3': 1, '4': 1, '5': 3, '10': 'cursor'},
    {'1': 'command_id', '3': 2, '4': 1, '5': 9, '10': 'commandId'},
    {
      '1': 'basket',
      '3': 10,
      '4': 1,
      '5': 11,
      '6': '.shopping.sync.v1.BasketChange',
      '9': 0,
      '10': 'basket'
    },
    {
      '1': 'shop',
      '3': 11,
      '4': 1,
      '5': 11,
      '6': '.shopping.sync.v1.ShopChange',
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
    'IgASgJUgljb21tYW5kSWQSOAoGYmFza2V0GAogASgLMh4uc2hvcHBpbmcuc3luYy52MS5CYXNr'
    'ZXRDaGFuZ2VIAFIGYmFza2V0EjIKBHNob3AYCyABKAsyHC5zaG9wcGluZy5zeW5jLnYxLlNob3'
    'BDaGFuZ2VIAFIEc2hvcEIICgZjaGFuZ2U=');

@$core.Deprecated('Use basketChangeDescriptor instead')
const BasketChange$json = {
  '1': 'BasketChange',
  '2': [
    {
      '1': 'operation',
      '3': 1,
      '4': 1,
      '5': 14,
      '6': '.shopping.sync.v1.ChangeOperation',
      '10': 'operation'
    },
    {
      '1': 'snapshot',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.shopping.sync.v1.BasketSnapshot',
      '10': 'snapshot'
    },
    {'1': 'basket_id', '3': 3, '4': 1, '5': 9, '10': 'basketId'},
    {'1': 'version', '3': 4, '4': 1, '5': 3, '10': 'version'},
  ],
};

/// Descriptor for `BasketChange`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List basketChangeDescriptor = $convert.base64Decode(
    'CgxCYXNrZXRDaGFuZ2USPwoJb3BlcmF0aW9uGAEgASgOMiEuc2hvcHBpbmcuc3luYy52MS5DaG'
    'FuZ2VPcGVyYXRpb25SCW9wZXJhdGlvbhI8CghzbmFwc2hvdBgCIAEoCzIgLnNob3BwaW5nLnN5'
    'bmMudjEuQmFza2V0U25hcHNob3RSCHNuYXBzaG90EhsKCWJhc2tldF9pZBgDIAEoCVIIYmFza2'
    'V0SWQSGAoHdmVyc2lvbhgEIAEoA1IHdmVyc2lvbg==');

@$core.Deprecated('Use shopChangeDescriptor instead')
const ShopChange$json = {
  '1': 'ShopChange',
  '2': [
    {
      '1': 'operation',
      '3': 1,
      '4': 1,
      '5': 14,
      '6': '.shopping.sync.v1.ChangeOperation',
      '10': 'operation'
    },
    {
      '1': 'snapshot',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.shopping.sync.v1.ShopSnapshot',
      '10': 'snapshot'
    },
    {'1': 'shop_id', '3': 3, '4': 1, '5': 9, '10': 'shopId'},
    {'1': 'version', '3': 4, '4': 1, '5': 3, '10': 'version'},
  ],
};

/// Descriptor for `ShopChange`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List shopChangeDescriptor = $convert.base64Decode(
    'CgpTaG9wQ2hhbmdlEj8KCW9wZXJhdGlvbhgBIAEoDjIhLnNob3BwaW5nLnN5bmMudjEuQ2hhbm'
    'dlT3BlcmF0aW9uUglvcGVyYXRpb24SOgoIc25hcHNob3QYAiABKAsyHi5zaG9wcGluZy5zeW5j'
    'LnYxLlNob3BTbmFwc2hvdFIIc25hcHNob3QSFwoHc2hvcF9pZBgDIAEoCVIGc2hvcElkEhgKB3'
    'ZlcnNpb24YBCABKANSB3ZlcnNpb24=');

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
      '6': '.shopping.sync.v1.BasketItemSnapshot',
      '10': 'items'
    },
    {'1': 'member_count', '3': 5, '4': 1, '5': 5, '10': 'memberCount'},
  ],
};

/// Descriptor for `BasketSnapshot`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List basketSnapshotDescriptor = $convert.base64Decode(
    'Cg5CYXNrZXRTbmFwc2hvdBIOCgJpZBgBIAEoCVICaWQSEgoEbmFtZRgCIAEoCVIEbmFtZRIYCg'
    'd2ZXJzaW9uGAMgASgDUgd2ZXJzaW9uEjoKBWl0ZW1zGAQgAygLMiQuc2hvcHBpbmcuc3luYy52'
    'MS5CYXNrZXRJdGVtU25hcHNob3RSBWl0ZW1zEiEKDG1lbWJlcl9jb3VudBgFIAEoBVILbWVtYm'
    'VyQ291bnQ=');

@$core.Deprecated('Use basketItemSnapshotDescriptor instead')
const BasketItemSnapshot$json = {
  '1': 'BasketItemSnapshot',
  '2': [
    {'1': 'id', '3': 1, '4': 1, '5': 9, '10': 'id'},
    {'1': 'canonical_item_id', '3': 2, '4': 1, '5': 9, '10': 'canonicalItemId'},
    {'1': 'name', '3': 3, '4': 1, '5': 9, '10': 'name'},
  ],
};

/// Descriptor for `BasketItemSnapshot`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List basketItemSnapshotDescriptor = $convert.base64Decode(
    'ChJCYXNrZXRJdGVtU25hcHNob3QSDgoCaWQYASABKAlSAmlkEioKEWNhbm9uaWNhbF9pdGVtX2'
    'lkGAIgASgJUg9jYW5vbmljYWxJdGVtSWQSEgoEbmFtZRgDIAEoCVIEbmFtZQ==');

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
  ],
};

/// Descriptor for `ShopSnapshot`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List shopSnapshotDescriptor = $convert.base64Decode(
    'CgxTaG9wU25hcHNob3QSDgoCaWQYASABKAlSAmlkEhIKBG5hbWUYAiABKAlSBG5hbWUSGAoHdm'
    'Vyc2lvbhgDIAEoA1IHdmVyc2lvbhI7ChpvcmRlcmVkX2Nhbm9uaWNhbF9pdGVtX2lkcxgEIAMo'
    'CVIXb3JkZXJlZENhbm9uaWNhbEl0ZW1JZHMSIQoMbWVtYmVyX2NvdW50GAUgASgFUgttZW1iZX'
    'JDb3VudA==');
