class DeviceCredentials {
  final String deviceId;
  final String deviceSecret;
  const DeviceCredentials(this.deviceId, this.deviceSecret);
}

class AppInfo {
  final String package;
  final String? label;
  final String? version;
  const AppInfo(this.package, {this.label, this.version});

  Map<String, dynamic> toJson() => {
        'package': package,
        if (label != null) 'label': label,
        if (version != null) 'version': version,
      };
}

class CommandResult {
  final String commandId;

  /// "done" or "rejected"
  final String status;
  const CommandResult(this.commandId, this.status);

  Map<String, dynamic> toJson() => {'command_id': commandId, 'status': status};
}

class SyncRequest {
  final bool sessionOpen;
  final String? ticketUsed;
  final List<CommandResult>? results;
  final List<AppInfo>? apps;

  /// This phone's current RustDesk ID; the server updates the device row if it changed.
  final String? rustdeskId;
  const SyncRequest({
    required this.sessionOpen,
    this.ticketUsed,
    this.results,
    this.apps,
    this.rustdeskId,
  });

  Map<String, dynamic> toJson() => {
        'session_open': sessionOpen,
        if (ticketUsed != null) 'ticket_used': ticketUsed,
        if (results != null) 'results': results!.map((e) => e.toJson()).toList(),
        if (apps != null) 'apps': apps!.map((e) => e.toJson()).toList(),
        if (rustdeskId != null && rustdeskId!.isNotEmpty) 'rustdesk_id': rustdeskId,
      };
}

class Ticket {
  final String id;
  final String managerRustdeskId;
  final DateTime expiresAt;
  const Ticket(this.id, this.managerRustdeskId, this.expiresAt);

  factory Ticket.fromJson(Map<String, dynamic> j) => Ticket(
        j['id'] as String,
        j['manager_rustdesk_id'] as String,
        DateTime.parse(j['expires_at'] as String).toUtc(),
      );
}

class RemoteCommand {
  final String id;
  final String kind;
  final String arg;
  const RemoteCommand(this.id, this.kind, this.arg);

  factory RemoteCommand.fromJson(Map<String, dynamic> j) => RemoteCommand(
        j['id'] as String,
        j['kind'] as String,
        (j['arg'] as String?) ?? '',
      );
}

class SyncResponse {
  /// "active" | "revoked" | "expired" (server consentState)
  final String consent;
  final String managerName;
  final DateTime consentExpiresAt;
  final Ticket? ticket;
  final List<RemoteCommand> commands;
  const SyncResponse({
    required this.consent,
    required this.managerName,
    required this.consentExpiresAt,
    this.ticket,
    this.commands = const [],
  });

  /// Only an explicit "active" keeps the registration; anything else ends it.
  bool get consentActive => consent == 'active';

  factory SyncResponse.fromJson(Map<String, dynamic> j) => SyncResponse(
        consent: j['consent'] as String,
        managerName: (j['manager_name'] as String?) ?? '',
        consentExpiresAt: DateTime.parse(j['consent_expires_at'] as String).toUtc(),
        ticket: j['ticket'] == null
            ? null
            : Ticket.fromJson(j['ticket'] as Map<String, dynamic>),
        commands: ((j['commands'] as List?) ?? const [])
            .map((e) => RemoteCommand.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
}

class NotRegistered implements Exception {
  @override
  String toString() => 'NotRegistered';
}

class ConsentApiException implements Exception {
  final int status;
  final String code;
  const ConsentApiException(this.status, this.code);
  @override
  String toString() => 'ConsentApiException($status, $code)';
}
