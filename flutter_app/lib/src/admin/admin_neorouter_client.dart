import '../api_client.dart';

/// What one kind of work has on the connected router: how many models it
/// lists, how many of those are NeoRouter's own auto models, and how many more
/// the key may not use. [error] is set when the router refused this list.
class NeoRouterOffer {
  const NeoRouterOffer({
    required this.models,
    required this.auto,
    required this.notAllowed,
    this.error,
  });

  final int models;
  final int auto;
  final int notAllowed;
  final String? error;

  bool get empty => models + auto == 0;
}

/// The server-wide NeoRouter connection as the admin API reports it.
class NeoRouterState {
  const NeoRouterState({
    required this.connected,
    required this.address,
    required this.reachable,
    required this.unreachableReason,
    required this.roles,
    required this.activeRoles,
    required this.offers,
  });

  final bool connected;
  final String? address;

  /// False when the router did not answer the last time the server asked.
  final bool reachable;
  final String? unreachableReason;

  /// Every kind of work the router can take, in display order.
  final List<String> roles;

  /// The ones switched on.
  final Set<String> activeRoles;
  final Map<String, NeoRouterOffer> offers;

  factory NeoRouterState.fromJson(Map<String, dynamic> json) {
    final offer = json['offer'];
    final counts = offer is Map ? offer['roles'] : null;
    final hidden = offer is Map ? offer['notAllowed'] : null;
    final offers = <String, NeoRouterOffer>{};
    if (counts is Map) {
      for (final entry in counts.entries) {
        final value = entry.value is Map ? entry.value as Map : const {};
        offers[entry.key.toString()] = NeoRouterOffer(
          models: int.tryParse('${value['models']}') ?? 0,
          auto: int.tryParse('${value['auto']}') ?? 0,
          notAllowed: hidden is Map
              ? int.tryParse('${hidden[entry.key]}') ?? 0
              : 0,
          error: value['error']?.toString(),
        );
      }
    }
    List<String> strings(Object? value) => value is List
        ? value.map((item) => item.toString()).toList(growable: false)
        : const <String>[];
    return NeoRouterState(
      connected: json['connected'] == true,
      address: json['address']?.toString(),
      reachable: json['reachable'] == true,
      unreachableReason: json['unreachableReason']?.toString(),
      roles: strings(json['allRoles']),
      activeRoles: strings(json['roles']).toSet(),
      offers: offers,
    );
  }
}

/// A started sign-in: the NeoRouter page to approve on and the code it shows.
class NeoRouterSignIn {
  const NeoRouterSignIn({
    required this.id,
    required this.url,
    required this.userCode,
  });

  final String id;
  final String url;
  final String userCode;
}

/// A NeoRouter mailbox this server's key may send from.
class NeoRouterMailbox {
  const NeoRouterMailbox({
    required this.id,
    required this.name,
    required this.emailAddress,
    required this.displayName,
  });

  final String id;
  final String name;
  final String emailAddress;
  final String displayName;

  /// "Name <address>", or whichever of the two is set.
  String get label {
    final title = displayName.isNotEmpty ? displayName : name;
    if (title.isEmpty) return emailAddress;
    if (emailAddress.isEmpty) return title;
    return '$title <$emailAddress>';
  }
}

/// How service mail is sent: SMTP from the environment ([mailbox] null) or a
/// NeoRouter mailbox, with the mailboxes that can be chosen.
class ServiceEmailState {
  const ServiceEmailState({
    required this.connected,
    required this.mailbox,
    required this.mailboxes,
    required this.error,
    required this.mailOff,
    required this.smtpConfigured,
  });

  final bool connected;
  final String? mailbox;
  final List<NeoRouterMailbox> mailboxes;

  /// Email is an extension of NeoRouter, and it is turned off there.
  final bool mailOff;

  /// The server settings can send mail on their own.
  final bool smtpConfigured;

  /// Set when NeoRouter did not list its mailboxes.
  final String? error;

  factory ServiceEmailState.fromJson(Map<String, dynamic> json) {
    final list = json['mailboxes'];
    return ServiceEmailState(
      connected: json['connected'] == true,
      mailbox: json['mailbox']?.toString(),
      mailboxes: list is List
          ? list
                .whereType<Map>()
                .map(
                  (item) => NeoRouterMailbox(
                    id: item['id'].toString(),
                    name: item['name']?.toString() ?? '',
                    emailAddress: item['emailAddress']?.toString() ?? '',
                    displayName: item['displayName']?.toString() ?? '',
                  ),
                )
                .toList(growable: false)
          : const <NeoRouterMailbox>[],
      error: json['error']?.toString(),
      mailOff: json['mailOff'] == true,
      smtpConfigured: json['smtpConfigured'] == true,
    );
  }
}

/// The NeoRouter endpoints of the admin API.
class AdminNeoRouterClient {
  const AdminNeoRouterClient(this.api);

  final NeoRecallApiClient api;

  static const String _base = '/api/v1/admin/neorouter';

  Future<NeoRouterState> load() async => NeoRouterState.fromJson(
    Map<String, dynamic>.from(await api.request('GET', _base) as Map),
  );

  Future<NeoRouterSignIn> begin(String address) async {
    final body =
        await api.request(
              'POST',
              '$_base/connect',
              body: <String, dynamic>{'address': address},
            )
            as Map;
    return NeoRouterSignIn(
      id: body['id'].toString(),
      url: body['url'].toString(),
      userCode: body['userCode']?.toString() ?? '',
    );
  }

  /// `pending`, `completed` or `failed` (with [error] saying why).
  Future<({String status, String? error})> poll(String id) async {
    final body = await api.request('GET', '$_base/connect/$id') as Map;
    return (
      status: body['status'].toString(),
      error: body['error']?.toString(),
    );
  }

  Future<void> setRoles(Iterable<String> roles) => api.request(
    'PUT',
    '$_base/roles',
    body: <String, dynamic>{'roles': roles.toList(growable: false)},
  );

  Future<void> disconnect() => api.request('DELETE', _base);

  Future<ServiceEmailState> loadEmail() async => ServiceEmailState.fromJson(
    Map<String, dynamic>.from(await api.request('GET', '$_base/email') as Map),
  );

  /// Sends service mail from the mailbox; null goes back to server settings.
  Future<void> setMailbox(String? id) => api.request(
    'PUT',
    '$_base/email',
    body: <String, dynamic>{'mailbox': id},
  );

  /// Mails the signed-in admin a test message; returns the address.
  Future<String> sendTestEmail() async {
    final body = await api.request('POST', '$_base/email/test') as Map;
    return body['sentTo']?.toString() ?? '';
  }
}
