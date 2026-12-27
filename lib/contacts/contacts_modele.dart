// ignore_for_file: invalid_use_of_protected_member, unused_element, unused_element_parameter
part of 'contacts.dart';

class Contact {
  String id, name, email, phone, org, notes;
  String? gid, etag; // identifiant et version chez Google (null = contact local)
  Contact(this.id, {this.name = '', this.email = '', this.phone = '', this.org = '', this.notes = '', this.gid, this.etag});
  /// Forme utilisée dans les champs À / Cc / Cci : « Nom <adresse> »
  String get display => name.trim().isEmpty ? email : '${name.replaceAll(',', ' ').trim()} <$email>';
  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'email': email, 'phone': phone, 'org': org, 'notes': notes, 'gid': gid, 'etag': etag};
  factory Contact.fromJson(Map<String, dynamic> j) => Contact(j['id'], name: j['name'] ?? '', email: j['email'] ?? '', phone: j['phone'] ?? '', org: j['org'] ?? '', notes: j['notes'] ?? '', gid: j['gid'], etag: j['etag']);
}

File _file(String dir) => File('$dir${Platform.pathSeparator}contacts.json');

List<Contact> loadContacts(String dir) {
  try {
    return (jsonDecode(_file(dir).readAsStringSync()) as List).map((e) => Contact.fromJson(e)).toList();
  } catch (_) {
    return [];
  }
}

void saveContacts(String dir, List<Contact> l) {
  try {
    _file(dir).writeAsStringSync(jsonEncode(l.map((c) => c.toJson()).toList()));
  } catch (_) {}
}

/// Liste de diffusion : un nom et les identifiants des contacts membres.
class ContactList {
  String id, name;
  List<String> members;
  ContactList(this.id, this.name, [List<String>? members]) : members = members ?? [];
  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'members': members};
  factory ContactList.fromJson(Map<String, dynamic> j) => ContactList(
    (j['id'] ?? '').toString(),
    (j['name'] ?? '').toString(),
    [for (final m in (j['members'] as List? ?? [])) m.toString()],
  );
}

File _listsFile(String dir) => File('$dir${Platform.pathSeparator}listes_contacts.json');

List<ContactList> loadLists(String dir) {
  try {
    return (jsonDecode(_listsFile(dir).readAsStringSync()) as List)
        .map((e) => ContactList.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  } catch (_) {
    return [];
  }
}

void saveLists(String dir, List<ContactList> l) {
  try {
    _listsFile(dir).writeAsStringSync(jsonEncode(l.map((x) => x.toJson()).toList()));
  } catch (_) {}
}

/// Adresses des membres d'une liste, sous la forme « Nom <adresse>, … ».
String listAddresses(ContactList l, List<Contact> all) => [
  for (final id in l.members)
    for (final c in all)
      if (c.id == id && c.email.isNotEmpty) c.display,
].join(', ');
