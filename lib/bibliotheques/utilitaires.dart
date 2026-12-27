// ignore_for_file: invalid_use_of_protected_member, unused_element, unused_element_parameter
part of '../main.dart';

const _wdLong = [
  'lundi',
  'mardi',
  'mercredi',
  'jeudi',
  'vendredi',
  'samedi',
  'dimanche',
];

String _dlong(DateTime? d) {
  if (d == null) return '';
  String t(int v) => v.toString().padLeft(2, '0');
  return '${_wdLong[d.weekday - 1]} ${t(d.day)}/${t(d.month)}/${d.year} à ${t(d.hour)}:${t(d.minute)}';
}

String _esc(String s) =>
    s.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;');

String _fmt(DateTime? d) => d == null
    ? ''
    : '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')} ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

String _noFixedHeight(String h) => h
    .replaceAll(
  RegExp(
    r'(?:(?<![-\w])height|max-height|min-height)\s*:\s*[^;"'
    "'"
    r'>]+;?',
    caseSensitive: false,
  ),
  '',
)
    .replaceAll(
  RegExp(
    r'\sheight\s*=\s*("[^"]*"|'
    "'"
    r'[^'
    "'"
    r']*'
    "'"
    r'|\w+)',
    caseSensitive: false,
  ),
  '',
);
