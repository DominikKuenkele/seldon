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

import 'package:protobuf/protobuf.dart' as $pb;

class CommandStatus extends $pb.ProtobufEnum {
  static const CommandStatus COMMAND_STATUS_UNSPECIFIED =
      CommandStatus._(0, _omitEnumNames ? '' : 'COMMAND_STATUS_UNSPECIFIED');
  static const CommandStatus COMMAND_STATUS_ACCEPTED =
      CommandStatus._(1, _omitEnumNames ? '' : 'COMMAND_STATUS_ACCEPTED');
  static const CommandStatus COMMAND_STATUS_REJECTED =
      CommandStatus._(2, _omitEnumNames ? '' : 'COMMAND_STATUS_REJECTED');

  static const $core.List<CommandStatus> values = <CommandStatus>[
    COMMAND_STATUS_UNSPECIFIED,
    COMMAND_STATUS_ACCEPTED,
    COMMAND_STATUS_REJECTED,
  ];

  static final $core.List<CommandStatus?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 2);
  static CommandStatus? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const CommandStatus._(super.value, super.name);
}

class EntityType extends $pb.ProtobufEnum {
  static const EntityType ENTITY_TYPE_UNSPECIFIED =
      EntityType._(0, _omitEnumNames ? '' : 'ENTITY_TYPE_UNSPECIFIED');
  static const EntityType ENTITY_TYPE_BASKET =
      EntityType._(1, _omitEnumNames ? '' : 'ENTITY_TYPE_BASKET');
  static const EntityType ENTITY_TYPE_SHOP =
      EntityType._(2, _omitEnumNames ? '' : 'ENTITY_TYPE_SHOP');

  static const $core.List<EntityType> values = <EntityType>[
    ENTITY_TYPE_UNSPECIFIED,
    ENTITY_TYPE_BASKET,
    ENTITY_TYPE_SHOP,
  ];

  static final $core.List<EntityType?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 2);
  static EntityType? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const EntityType._(super.value, super.name);
}

class ChangeOperation extends $pb.ProtobufEnum {
  static const ChangeOperation CHANGE_OPERATION_UNSPECIFIED = ChangeOperation._(
      0, _omitEnumNames ? '' : 'CHANGE_OPERATION_UNSPECIFIED');
  static const ChangeOperation CHANGE_OPERATION_UPSERT =
      ChangeOperation._(1, _omitEnumNames ? '' : 'CHANGE_OPERATION_UPSERT');
  static const ChangeOperation CHANGE_OPERATION_DELETE =
      ChangeOperation._(2, _omitEnumNames ? '' : 'CHANGE_OPERATION_DELETE');

  static const $core.List<ChangeOperation> values = <ChangeOperation>[
    CHANGE_OPERATION_UNSPECIFIED,
    CHANGE_OPERATION_UPSERT,
    CHANGE_OPERATION_DELETE,
  ];

  static final $core.List<ChangeOperation?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 2);
  static ChangeOperation? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const ChangeOperation._(super.value, super.name);
}

const $core.bool _omitEnumNames =
    $core.bool.fromEnvironment('protobuf.omit_enum_names');
