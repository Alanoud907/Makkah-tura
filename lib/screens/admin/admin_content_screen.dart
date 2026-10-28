import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:easy_localization/easy_localization.dart' hide TextDirection;
import 'package:http/http.dart' as http;

import '../../config/api_config.dart';
import '../../services/auth_service.dart';

class AdminContentApi {
  static Future<Map<String, dynamic>> request(
    String path, {
    String method = 'GET',
    Map<String, dynamic>? body,
  }) async {
    final uri = Uri.parse('${ApiConfig.baseUrl}/admin/content/$path');
    final headers = UserSession.authHeaders;
    final http.Response response;
    switch (method) {
      case 'POST':
        response = await http
            .post(uri, headers: headers, body: jsonEncode(body))
            .timeout(const Duration(seconds: 15));
        break;
      case 'PUT':
        response = await http
            .put(uri, headers: headers, body: jsonEncode(body))
            .timeout(const Duration(seconds: 15));
        break;
      case 'DELETE':
        response = await http
            .delete(uri, headers: headers)
            .timeout(const Duration(seconds: 15));
        break;
      default:
        response = await http
            .get(uri, headers: headers)
            .timeout(const Duration(seconds: 15));
    }
    final data = Map<String, dynamic>.from(jsonDecode(response.body) as Map);
    if (response.statusCode >= 400 || data['success'] != true) {
      throw Exception(data['error'] ?? 'Request failed');
    }
    return data;
  }
}

class AdminContentScreen extends StatefulWidget {
  final String resource;
  const AdminContentScreen({super.key, required this.resource});
  @override
  State<AdminContentScreen> createState() => _AdminContentScreenState();
}

class _AdminContentScreenState extends State<AdminContentScreen> {
  Map<String, dynamic> catalog = {};
  List<Map<String, dynamic>> records = [];
  bool loading = true;
  String? error;
  String search = '';
  bool get ar => context.locale.languageCode == 'ar';
  Map<String, dynamic> get schema => Map<String, dynamic>.from(
    (catalog['resources'] as Map)[widget.resource] as Map,
  );
  String local(Map row, String key) =>
      (row['${key}_${ar ? 'ar' : 'en'}'] ?? row['${key}_ar'] ?? '').toString();
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (!UserSession.isAdmin) {
      setState(() {
        loading = false;
        error = ar ? 'صلاحية المدير مطلوبة' : 'Admin access required';
      });
      return;
    }
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final results = await Future.wait([
        AdminContentApi.request('catalog'),
        AdminContentApi.request(widget.resource),
      ]);
      if (!mounted) return;
      setState(() {
        catalog = results[0];
        records = (results[1]['records'] as List)
            .map((x) => Map<String, dynamic>.from(x as Map))
            .toList();
        loading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          loading = false;
          error = e.toString();
        });
      }
    }
  }

  String recordKey(Map row) =>
      (schema['pk'] as List).map((k) => row[k].toString()).join(':');
  String label(Map row) {
    for (final prefix in ['name', 'title']) {
      final text = local(row, prefix);
      if (text.isNotEmpty) return text;
    }
    final parts = <String>[];
    for (final value in schema['fields'] as List) {
      final f = value as Map;
      if (f['kind'] != 'relation') continue;
      final choices = (catalog['options'] as Map)[f['relation']] as List;
      for (final choice in choices) {
        if ((choice as Map)['id'].toString() == row[f['key']].toString()) {
          parts.add(local(choice, 'label'));
        }
      }
    }
    return parts.isEmpty ? recordKey(row) : parts.join(' — ');
  }

  Future<void> edit([Map<String, dynamic>? row]) async {
    final changed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _ContentForm(
        resource: widget.resource,
        schema: schema,
        options: Map<String, dynamic>.from(catalog['options'] as Map),
        row: row,
      ),
    );
    if (changed == true && mounted) await _load();
  }

  Future<void> remove(Map<String, dynamic> row) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ar ? 'حذف ${label(row)}؟' : 'Delete ${label(row)}?'),
        content: Text(
          ar
              ? 'سيحذف السجل وروابطه التابعة عند وجودها. لا يمكن التراجع عن الحذف من التطبيق.'
              : 'This deletes the record and any dependent links. It cannot be undone in the app.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(ar ? 'إلغاء' : 'Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(ar ? 'حذف' : 'Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await AdminContentApi.request(
        '${widget.resource}/${recordKey(row)}',
        method: 'DELETE',
      );
      if (mounted) await _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.toString())));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final shown = records
        .where((r) => label(r).toLowerCase().contains(search.toLowerCase()))
        .toList();
    return Scaffold(
      appBar: AppBar(
        title: Text(
          catalog.isEmpty
              ? (ar ? 'إدارة المحتوى' : 'Content management')
              : local(schema, 'title'),
        ),
        actions: [
          IconButton(onPressed: _load, icon: const Icon(Icons.refresh)),
        ],
      ),
      floatingActionButton: loading || error != null
          ? null
          : FloatingActionButton(
              onPressed: () => edit(),
              child: const Icon(Icons.add),
            ),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : error != null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(error!),
                    TextButton(
                      onPressed: _load,
                      child: Text(ar ? 'إعادة المحاولة' : 'Retry'),
                    ),
                  ],
                ),
              ),
            )
          : Column(
              children: [
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: TextField(
                    onChanged: (v) => setState(() {
                      search = v;
                    }),
                    decoration: InputDecoration(
                      labelText: ar ? 'بحث' : 'Search',
                      prefixIcon: const Icon(Icons.search),
                    ),
                  ),
                ),
                Expanded(
                  child: RefreshIndicator(
                    onRefresh: _load,
                    child: ListView.builder(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.only(bottom: 100),
                      itemCount: shown.isEmpty ? 1 : shown.length,
                      itemBuilder: (_, index) {
                        if (shown.isEmpty) {
                          return ListTile(
                            title: Text(ar ? 'لا توجد سجلات' : 'No records'),
                          );
                        }
                        final row = shown[index];
                        return ListTile(
                          title: Text(label(row)),
                          subtitle: Text(
                            widget.resource == 'shops'
                                ? (row['is_active'] == 1
                                      ? (ar ? 'ظاهر للمستخدم' : 'Visible')
                                      : (ar ? 'مخفي' : 'Hidden'))
                                : (row['source_name'] ??
                                          row['notes_ar'] ??
                                          row['image'] ??
                                          '')
                                      .toString(),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          onTap: () => edit(row),
                          trailing: PopupMenuButton<String>(
                            onSelected: (v) =>
                                v == 'edit' ? edit(row) : remove(row),
                            itemBuilder: (_) => [
                              PopupMenuItem(
                                value: 'edit',
                                child: Text(ar ? 'تعديل' : 'Edit'),
                              ),
                              PopupMenuItem(
                                value: 'delete',
                                child: Text(ar ? 'حذف' : 'Delete'),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}

class _ContentForm extends StatefulWidget {
  final String resource;
  final Map<String, dynamic> schema, options;
  final Map<String, dynamic>? row;
  const _ContentForm({
    required this.resource,
    required this.schema,
    required this.options,
    this.row,
  });
  @override
  State<_ContentForm> createState() => _ContentFormState();
}

class _ContentFormState extends State<_ContentForm> {
  final form = GlobalKey<FormState>();
  final controllers = <String, TextEditingController>{};
  final values = <String, dynamic>{};
  bool busy = false;
  String? error;
  bool get ar => context.locale.languageCode == 'ar';
  List<Map<String, dynamic>> get fields => (widget.schema['fields'] as List)
      .map((x) => Map<String, dynamic>.from(x as Map))
      .toList();
  @override
  void initState() {
    super.initState();
    for (final f in fields) {
      final key = f['key'] as String;
      final kind = f['kind'];
      final raw = widget.row?[key];
      if (kind == 'bool') {
        values[key] = raw == null ? 1 : int.tryParse(raw.toString()) ?? 0;
      } else if (kind == 'relation') {
        values[key] = raw == null ? null : int.tryParse(raw.toString());
      } else {
        controllers[key] = TextEditingController(
          text:
              raw?.toString() ??
              (kind == 'date'
                  ? DateTime.now().toIso8601String().substring(0, 10)
                  : kind == 'integer'
                  ? '0'
                  : ''),
        );
      }
    }
  }

  @override
  void dispose() {
    for (final c in controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> save() async {
    if (!form.currentState!.validate()) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final payload = <String, dynamic>{
        ...values,
        for (final e in controllers.entries) e.key: e.value.text.trim(),
      };
      final key = widget.row == null
          ? ''
          : '/${(widget.schema['pk'] as List).map((k) => widget.row![k].toString()).join(':')}';
      await AdminContentApi.request(
        '${widget.resource}$key',
        method: widget.row == null ? 'POST' : 'PUT',
        body: payload,
      );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          busy = false;
          error = e.toString();
        });
      }
    }
  }

  Widget input(Map<String, dynamic> f) {
    final key = f['key'] as String;
    final kind = f['kind'];
    final title = (f['label_${ar ? 'ar' : 'en'}'] ?? f['label_ar']).toString();
    final disabled =
        busy ||
        (widget.row != null && (widget.schema['pk'] as List).contains(key));
    if (kind == 'bool') {
      return SwitchListTile(
        title: Text(title),
        value: values[key] == 1,
        onChanged: disabled
            ? null
            : (v) => setState(() {
                values[key] = v ? 1 : 0;
              }),
      );
    }
    if (kind == 'relation') {
      final choices = (widget.options[f['relation']] as List)
          .map((x) => Map<String, dynamic>.from(x as Map))
          .toList();
      return DropdownButtonFormField<int>(
        initialValue: values[key] as int?,
        isExpanded: true,
        decoration: InputDecoration(
          labelText: title,
          border: const OutlineInputBorder(),
        ),
        items: choices
            .map(
              (r) => DropdownMenuItem(
                value: int.parse(r['id'].toString()),
                child: Text(
                  (r['label_${ar ? 'ar' : 'en'}'] ?? r['label_ar']).toString(),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            )
            .toList(),
        onChanged: disabled ? null : (v) => values[key] = v,
        validator: (v) =>
            v == null ? (ar ? 'اختاري قيمة' : 'Select a value') : null,
      );
    }
    return TextFormField(
      controller: controllers[key],
      enabled: !disabled,
      textDirection:
          ['url', 'date', 'image', 'integer'].contains(kind) ||
              key.endsWith('_en')
          ? TextDirection.ltr
          : TextDirection.rtl,
      minLines: kind == 'multiline' ? 2 : 1,
      maxLines: kind == 'multiline' ? 5 : 1,
      keyboardType: kind == 'integer'
          ? TextInputType.number
          : kind == 'url'
          ? TextInputType.url
          : TextInputType.multiline,
      decoration: InputDecoration(
        labelText: title,
        hintText: kind == 'date'
            ? 'YYYY-MM-DD'
            : kind == 'image'
            ? 'https://… or assets/images/…'
            : null,
        border: const OutlineInputBorder(),
      ),
      validator: (v) {
        final text = v?.trim() ?? '';
        if (f['required'] == true && text.isEmpty) {
          return ar ? 'حقل مطلوب' : 'Required';
        }
        if (text.isNotEmpty &&
            kind == 'integer' &&
            int.tryParse(text) == null) {
          return ar ? 'أدخلي عددًا صحيحًا' : 'Enter an integer';
        }
        if (text.isNotEmpty && kind == 'url') {
          final uri = Uri.tryParse(text);
          if (uri == null ||
              !['http', 'https'].contains(uri.scheme) ||
              uri.host.isEmpty) {
            return ar ? 'رابط غير صالح' : 'Invalid URL';
          }
        }
        return null;
      },
    );
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !busy,
    child: AlertDialog(
      title: Text(
        ar
            ? (widget.row == null ? 'إضافة سجل' : 'تعديل سجل')
            : (widget.row == null ? 'Add record' : 'Edit record'),
      ),
      content: SizedBox(
        width: 560,
        child: SingleChildScrollView(
          child: Form(
            key: form,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final f in fields)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    child: input(f),
                  ),
                if (error != null)
                  Text(error!, style: const TextStyle(color: Colors.red)),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: busy ? null : () => Navigator.pop(context, false),
          child: Text(ar ? 'إلغاء' : 'Cancel'),
        ),
        FilledButton(
          onPressed: busy ? null : save,
          child: Text(
            busy ? (ar ? 'جارٍ الحفظ' : 'Saving') : (ar ? 'حفظ' : 'Save'),
          ),
        ),
      ],
    ),
  );
}
