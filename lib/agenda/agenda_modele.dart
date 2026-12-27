// ignore_for_file: invalid_use_of_protected_member, unused_element, unused_element_parameter
part of 'agenda.dart';

const _jours = ['LUN', 'MAR', 'MER', 'JEU', 'VEN', 'SAM', 'DIM'];

const _joursL = ['lundi', 'mardi', 'mercredi', 'jeudi', 'vendredi', 'samedi', 'dimanche'];

const _mois = ['janvier', 'février', 'mars', 'avril', 'mai', 'juin', 'juillet', 'août', 'septembre', 'octobre', 'novembre', 'décembre'];

const _palette = [0xFF1B63D6, 0xFF2E8B6E, 0xFFB5651D, 0xFF8E44AD, 0xFFC0392B, 0xFF16808D];

int _days(DateTime a, DateTime b) => DateTime.utc(b.year, b.month, b.day).difference(DateTime.utc(a.year, a.month, a.day)).inDays;

DateTime _d(DateTime t) => DateTime(t.year, t.month, t.day);

DateTime _add(DateTime t, int n) => DateTime(t.year, t.month, t.day + n);

DateTime _monday(DateTime t) => DateTime(t.year, t.month, t.day - (t.weekday - 1));

bool _same(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

String _hm(DateTime t) => '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

String _dfmt(DateTime d) => '${_joursL[d.weekday - 1]} ${d.day} ${_mois[d.month - 1]} ${d.year}';

class Cal {
  String id, name;
  int color;
  bool on, ro; // ro = lecture seule
  String? gid; // identifiant du calendrier chez Google (null = calendrier local)
  Cal(this.id, this.name, this.color, [this.on = true, this.gid, this.ro = false]);
  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'color': color, 'on': on, 'gid': gid, 'ro': ro};
  factory Cal.fromJson(Map<String, dynamic> j) => Cal(j['id'], j['name'], j['color'], j['on'] ?? true, j['gid'], j['ro'] ?? false);
}

class Ev {
  String id, title, cal, place, notes;
  DateTime start, end;
  bool allDay;
  String? gid; // identifiant de l'évènement chez Google
  String freq = 'none'; // none | daily | weekly | monthly | yearly
  int interval = 1;
  DateTime? until; // dernier jour de la répétition (null = sans fin)
  Ev? master; // pour une occurrence affichée : l'évènement d'origine (non enregistré)
  Ev(this.id, this.title, this.cal, this.start, this.end, {this.allDay = false, this.place = '', this.notes = ''});
  Map<String, dynamic> toJson() => {'id': id, 'title': title, 'cal': cal, 'start': start.toIso8601String(), 'end': end.toIso8601String(), 'allDay': allDay, 'place': place, 'notes': notes, 'gid': gid, 'freq': freq, 'interval': interval, 'until': until?.toIso8601String()};
  factory Ev.fromJson(Map<String, dynamic> j) => Ev(j['id'], j['title'], j['cal'], DateTime.parse(j['start']), DateTime.parse(j['end']), allDay: j['allDay'] ?? false, place: j['place'] ?? '', notes: j['notes'] ?? '')..gid = j['gid']..freq = j['freq'] ?? 'none'..interval = j['interval'] ?? 1..until = j['until'] == null ? null : DateTime.parse(j['until']);
}

const _hh = 56.0;
