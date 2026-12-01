import 'dart:typed_data';

import '../services/oneplace_session.dart';
import '../theme/app_theme.dart';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class TodoScreen extends StatefulWidget {
  const TodoScreen({super.key, required this.roomId});

  final dynamic roomId;

  @override
  State<TodoScreen> createState() => _TodoScreenState();
}

class _TodoScreenState extends State<TodoScreen> {
  static Color get brown => AppColors.brown;
  static Color get teal => AppColors.teal;
  static Color get cream => AppColors.cream;
  static Color get offWhite => AppColors.offWhite;

  bool _isLoading = true;
  bool _isParent = false;
  List<Map<String, dynamic>> _todos = [];
  List<Map<String, dynamic>> _childrenInRoom = [];
  Map<String, String> _memberNames = {};

  String? _uploadingTodoId;
  RealtimeChannel? _todosChannel;

  @override
  void initState() {
    super.initState();
    _loadData();
    _subscribeTodos();
  }

  @override
  void dispose() {
    final channel = _todosChannel;
    if (channel != null) {
      Supabase.instance.client.removeChannel(channel);
    }
    super.dispose();
  }

  void _subscribeTodos() {
    _todosChannel =
        Supabase.instance.client
            .channel('todo-screen-${widget.roomId}')
            .onPostgresChanges(
              event: PostgresChangeEvent.all,
              schema: 'public',
              table: 'todos',
              filter: PostgresChangeFilter(
                type: PostgresChangeFilterType.eq,
                column: 'id_room',
                value: widget.roomId.toString(),
              ),
              callback: (_) => _loadData(),
            )
          ..subscribe();
  }

  void _showRoleError(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message, style: GoogleFonts.kanit(fontSize: 11))),
    );
  }

  Future<bool> _requireParent(String message) async {
    final userId = Supabase.instance.client.auth.currentUser?.id;
    if (userId == null ||
        !await OnePlaceSession.isParent(widget.roomId, userId)) {
      _showRoleError(message);
      return false;
    }
    return true;
  }

  Future<bool> _requireAssignedChild(String todoId) async {
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) {
      _showRoleError('room.login_required'.tr());
      return false;
    }
    if (await OnePlaceSession.isParent(widget.roomId, user.id)) {
      _showRoleError('todo.only_assigned_child'.tr());
      return false;
    }
    final rows = await Supabase.instance.client
        .from('todos')
        .select('id_tugas')
        .eq('id_tugas', todoId)
        .eq('id_child', user.id)
        .limit(1);
    if (rows.isEmpty) {
      _showRoleError('todo.not_assigned_to_you'.tr());
      return false;
    }
    return true;
  }

  Future<void> _loadData() async {
    final supabase = Supabase.instance.client;
    final user = supabase.auth.currentUser;
    if (user == null) return;

    try {
      _isParent = await OnePlaceSession.isParent(widget.roomId, user.id);

      final todosQuery = supabase
          .from('todos')
          .select()
          .eq('id_room', widget.roomId);

      final todosData = _isParent
          ? await todosQuery.order('created_at', ascending: false)
          : await todosQuery
                .eq('id_child', user.id)
                .order('created_at', ascending: false);

      final childrenData = await supabase
          .from('child')
          .select('id_user, nama')
          .eq('id_room', widget.roomId);

      final parentsData = await supabase
          .from('parents')
          .select('id_user, nama')
          .eq('id_room', widget.roomId);

      final names = <String, String>{};
      for (final member in [
        ...List<Map<String, dynamic>>.from(parentsData),
        ...List<Map<String, dynamic>>.from(childrenData),
      ]) {
        final id = member['id_user']?.toString();
        if (id == null) continue;
        names[id] = member['nama'] as String? ?? 'todo.unknown_member'.tr();
      }

      if (mounted) {
        setState(() {
          _todos = List<Map<String, dynamic>>.from(todosData);
          _childrenInRoom = List<Map<String, dynamic>>.from(childrenData);
          _memberNames = names;
          _isLoading = false;
        });
      }
    } catch (e) {
      debugPrint('Gagal load todo: $e');
      if (mounted) setState(() => _isLoading = false);
    }
  }

  String _creatorName(Map<String, dynamic> todo) {
    final id = todo['id_parent']?.toString();
    if (id != null && _memberNames.containsKey(id)) {
      return _memberNames[id]!;
    }
    return 'profile.role_parent'.tr();
  }

  String _assignedName(Map<String, dynamic> todo) {
    final id = todo['id_child']?.toString();
    if (id != null && _memberNames.containsKey(id)) {
      return _memberNames[id]!;
    }
    return 'gallery_unknown_uploader'.tr();
  }

  String _formattedDate(dynamic createdAt) {
    if (createdAt == null) return 'todo.date_unknown'.tr();
    final dt = DateTime.tryParse(createdAt.toString())?.toLocal();
    if (dt == null) return 'todo.date_unknown'.tr();
    return DateFormat('d MMM yyyy', context.locale.languageCode).format(dt);
  }

  Future<void> _showAddTodoDialog() async {
    if (!await _requireParent('todo.parent_only_add'.tr())) return;

    if (_childrenInRoom.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('no_children_in_room'.tr())));
      return;
    }

    final titleController = TextEditingController();
    final descController = TextEditingController();
    String? selectedChildId = _childrenInRoom.first['id_user'];
    String selectedCategory = 'rumah';

    await showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              titlePadding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
              contentPadding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
              actionsPadding: const EdgeInsets.fromLTRB(12, 0, 16, 12),
              title: Text(
                'todo.add_task'.tr(),
                style: GoogleFonts.kanit(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'for_child'.tr(),
                      style: GoogleFonts.kanit(
                        fontSize: 10,
                        color: Colors.grey,
                      ),
                    ),
                    const SizedBox(height: 3),
                    DropdownButtonFormField<String>(
                      initialValue: selectedChildId,
                      items: _childrenInRoom.map((c) {
                        return DropdownMenuItem<String>(
                          value: c['id_user'] as String,
                          child: Text(
                            c['nama'] as String? ?? 'profile.role_child'.tr(),
                            style: GoogleFonts.kanit(fontSize: 11),
                          ),
                        );
                      }).toList(),
                      onChanged: (value) =>
                          setDialogState(() => selectedChildId = value),
                      decoration: const InputDecoration(
                        border: OutlineInputBorder(),
                        isDense: true,
                        contentPadding: EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 10,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'todo.category'.tr(),
                      style: GoogleFonts.kanit(
                        fontSize: 10,
                        color: Colors.grey,
                      ),
                    ),
                    const SizedBox(height: 3),
                    DropdownButtonFormField<String>(
                      initialValue: selectedCategory,
                      items: [
                        DropdownMenuItem<String>(
                          value: 'rumah',
                          child: Text(
                            'todo.category_home'.tr(),
                            style: GoogleFonts.kanit(fontSize: 11),
                          ),
                        ),
                        DropdownMenuItem<String>(
                          value: 'sekolah',
                          child: Text(
                            'todo.category_school'.tr(),
                            style: GoogleFonts.kanit(fontSize: 11),
                          ),
                        ),
                      ],
                      onChanged: (value) {
                        if (value != null) {
                          setDialogState(() => selectedCategory = value);
                        }
                      },
                      decoration: const InputDecoration(
                        border: OutlineInputBorder(),
                        isDense: true,
                        contentPadding: EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 10,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: titleController,
                      style: GoogleFonts.kanit(fontSize: 11),
                      decoration: InputDecoration(
                        labelText: 'todo.task_title'.tr(),
                        labelStyle: GoogleFonts.kanit(fontSize: 11),
                        border: const OutlineInputBorder(),
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 10,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: descController,
                      style: GoogleFonts.kanit(fontSize: 11),
                      maxLines: 2,
                      decoration: InputDecoration(
                        labelText: 'todo.description_optional'.tr(),
                        labelStyle: GoogleFonts.kanit(fontSize: 11),
                        border: const OutlineInputBorder(),
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 10,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: Text(
                    'cancel'.tr(),
                    style: GoogleFonts.kanit(fontSize: 12),
                  ),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: brown,
                    minimumSize: const Size(0, 34),
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                  ),
                  onPressed: () async {
                    final title = titleController.text.trim();
                    if (title.isEmpty || selectedChildId == null) return;

                    try {
                      final myId =
                          Supabase.instance.client.auth.currentUser!.id;

                      await Supabase.instance.client.from('todos').insert({
                        'id_room': widget.roomId,
                        'id_child': selectedChildId,
                        'id_parent': myId,
                        'judul': title,
                        'deskripsi_tugas': descController.text.trim(),
                        'kategori': selectedCategory,
                      });

                      await Supabase.instance.client
                          .from('notifications')
                          .insert({
                            'id_room': widget.roomId,
                            'id_recipient': selectedChildId,
                            'id_sender': myId,
                            'type': 'chores',
                            'title': 'Tugas Baru',
                            'body': 'Kamu dapat tugas baru: $title',
                            'meta': {
                              'kind': 'chore_new',
                              'params': {'title': title},
                            },
                          });

                      if (context.mounted) Navigator.pop(context);
                      _loadData();
                    } catch (e) {
                      debugPrint('Gagal nambah tugas: $e');
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('todo.add_failed'.tr())),
                        );
                      }
                    }
                  },
                  child: Text(
                    'save'.tr(),
                    style: GoogleFonts.kanit(fontSize: 12, color: Colors.white),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Future<void> _showEditTodoDialog(Map<String, dynamic> todo) async {
    if (!await _requireParent('todo.parent_only_edit'.tr())) return;

    final titleController = TextEditingController(
      text: todo['judul'] as String? ?? '',
    );
    final descController = TextEditingController(
      text: todo['deskripsi_tugas'] as String? ?? '',
    );
    final todoId = todo['id_tugas'] as String;
    String selectedCategory = (todo['kategori'] as String?) == 'sekolah'
        ? 'sekolah'
        : 'rumah';

    await showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              titlePadding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
              contentPadding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
              actionsPadding: const EdgeInsets.fromLTRB(12, 0, 16, 12),
              title: Text(
                'todo.edit_task'.tr(),
                style: GoogleFonts.kanit(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'todo.category'.tr(),
                      style: GoogleFonts.kanit(
                        fontSize: 10,
                        color: Colors.grey,
                      ),
                    ),
                    const SizedBox(height: 3),
                    DropdownButtonFormField<String>(
                      initialValue: selectedCategory,
                      items: [
                        DropdownMenuItem<String>(
                          value: 'rumah',
                          child: Text(
                            'todo.category_home'.tr(),
                            style: GoogleFonts.kanit(fontSize: 11),
                          ),
                        ),
                        DropdownMenuItem<String>(
                          value: 'sekolah',
                          child: Text(
                            'todo.category_school'.tr(),
                            style: GoogleFonts.kanit(fontSize: 11),
                          ),
                        ),
                      ],
                      onChanged: (value) {
                        if (value != null) {
                          setDialogState(() => selectedCategory = value);
                        }
                      },
                      decoration: const InputDecoration(
                        border: OutlineInputBorder(),
                        isDense: true,
                        contentPadding: EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 10,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: titleController,
                      style: GoogleFonts.kanit(fontSize: 11),
                      decoration: InputDecoration(
                        labelText: 'todo.task_title'.tr(),
                        labelStyle: GoogleFonts.kanit(fontSize: 11),
                        border: const OutlineInputBorder(),
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 10,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: descController,
                      style: GoogleFonts.kanit(fontSize: 11),
                      maxLines: 2,
                      decoration: InputDecoration(
                        labelText: 'todo.description_optional'.tr(),
                        labelStyle: GoogleFonts.kanit(fontSize: 11),
                        border: const OutlineInputBorder(),
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 10,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: Text(
                    'cancel'.tr(),
                    style: GoogleFonts.kanit(fontSize: 12),
                  ),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: brown,
                    minimumSize: const Size(0, 34),
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                  ),
                  onPressed: () async {
                    final title = titleController.text.trim();
                    if (title.isEmpty) return;

                    try {
                      await Supabase.instance.client
                          .from('todos')
                          .update({
                            'judul': title,
                            'deskripsi_tugas': descController.text.trim(),
                            'kategori': selectedCategory,
                          })
                          .eq('id_tugas', todoId);

                      if (context.mounted) Navigator.pop(context);
                      _loadData();
                    } catch (e) {
                      debugPrint('Gagal update tugas: $e');
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('todo.update_failed'.tr())),
                        );
                      }
                    }
                  },
                  child: Text(
                    'save'.tr(),
                    style: GoogleFonts.kanit(fontSize: 12, color: Colors.white),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Future<void> _deleteTodo(String todoId) async {
    if (!await _requireParent('todo.parent_only_delete'.tr())) return;

    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        title: Text(
          'todo.delete_task'.tr(),
          style: GoogleFonts.kanit(fontSize: 14, fontWeight: FontWeight.w600),
        ),
        content: Text(
          'todo.confirm_delete_task'.tr(),
          style: GoogleFonts.kanit(fontSize: 12),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(
              'cancel'.tr(),
              style: GoogleFonts.kanit(fontSize: 11, color: Colors.black54),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(
              'delete'.tr(),
              style: GoogleFonts.kanit(
                fontSize: 11,
                color: Colors.red,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    try {
      await Supabase.instance.client
          .from('todos')
          .delete()
          .eq('id_tugas', todoId);

      if (!mounted) return;
      _loadData();

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'todo.task_deleted'.tr(),
            style: GoogleFonts.kanit(fontSize: 11),
          ),
        ),
      );
    } catch (e) {
      debugPrint('Gagal menghapus tugas: $e');
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('todo.delete_failed'.tr())));
      }
    }
  }

  Future<void> _submitProof(String todoId) async {
    if (!await _requireAssignedChild(todoId)) return;

    try {
      final picker = ImagePicker();
      final XFile? picked = await picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 80,
      );

      if (picked == null) return;

      setState(() => _uploadingTodoId = todoId);

      final Uint8List bytes = await picked.readAsBytes();
      final supabase = Supabase.instance.client;
      final fileName =
          'chores/${widget.roomId}/${supabase.auth.currentUser!.id}/chore_${todoId}_${DateTime.now().millisecondsSinceEpoch}.jpg';

      await supabase.storage.from('chore-proof').uploadBinary(fileName, bytes);

      final url = supabase.storage.from('chore-proof').getPublicUrl(fileName);

      await supabase
          .from('todos')
          .update({'status': 'menunggu_verifikasi', 'bukti_foto': url})
          .eq('id_tugas', todoId);

      if (!mounted) return;
      _loadData();
    } catch (e) {
      debugPrint('Gagal kirim bukti: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('todo.proof_upload_failed'.tr())),
        );
      }
    } finally {
      if (mounted) setState(() => _uploadingTodoId = null);
    }
  }

  Future<void> _verifyTodo(String todoId) async {
    if (!await _requireParent('todo.parent_only_verify'.tr())) return;

    try {
      await Supabase.instance.client
          .from('todos')
          .update({'status': 'selesai'})
          .eq('id_tugas', todoId);
      _loadData();
    } catch (e) {
      debugPrint('Gagal verifikasi: $e');
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('todo.verify_failed'.tr())));
      }
    }
  }

  void _viewProofPhoto(String url) {
    showDialog(
      context: context,
      builder: (context) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.all(16),
        child: Stack(
          alignment: Alignment.topRight,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: Image.network(url, fit: BoxFit.contain),
            ),
            IconButton(
              onPressed: () => Navigator.pop(context),
              icon: Icon(Icons.close_rounded, color: Colors.white),
              style: IconButton.styleFrom(backgroundColor: Colors.black45),
            ),
          ],
        ),
      ),
    );
  }

  String _categoryLabel(String? category) {
    return category == 'sekolah'
        ? 'todo.category_school'.tr()
        : 'todo.category_home'.tr();
  }

  String _statusLabel(String status) {
    switch (status) {
      case 'menunggu_verifikasi':
        return 'todo.status_waiting_verification'.tr();
      case 'selesai':
        return 'todo.status_done'.tr();
      default:
        return 'todo.status_not_done'.tr();
    }
  }

  Widget _buildTodoIcon() {
    return Icon(Icons.checklist_rounded, color: Colors.black87, size: 18);
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    return Scaffold(
      backgroundColor: offWhite,
      body: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 16),
            decoration: BoxDecoration(
              color: cream,
              borderRadius: BorderRadius.only(
                bottomLeft: Radius.circular(26),
                bottomRight: Radius.circular(26),
              ),
            ),
            child: Column(
              children: [
                SafeArea(
                  bottom: false,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      GestureDetector(
                        onTap: () => Navigator.pop(context),
                        child: Container(
                          width: 30,
                          height: 30,
                          decoration: BoxDecoration(
                            color: brown,
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            Icons.chevron_left_rounded,
                            color: Colors.white,
                            size: 18,
                          ),
                        ),
                      ),
                      Text(
                        'chores'.tr(),
                        style: GoogleFonts.kanit(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: Colors.black87,
                        ),
                      ),
                      Container(
                        width: 30,
                        height: 30,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          Icons.notifications_none_rounded,
                          size: 16,
                          color: brown,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                if (_isParent)
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      GestureDetector(
                        onTap: _showAddTodoDialog,
                        child: Text(
                          'add_more'.tr(),
                          style: GoogleFonts.kanit(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: brown,
                          ),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
          Expanded(
            child: _todos.isEmpty
                ? Center(
                    child: Text(
                      _isParent
                          ? 'todo.no_todos_parent'.tr()
                          : 'todo.no_todos_child'.tr(),
                      textAlign: TextAlign.center,
                      style: GoogleFonts.kanit(
                        fontSize: 11,
                        color: Colors.black45,
                      ),
                    ),
                  )
                : SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(16, 20, 16, 16),
                    child: Stack(
                      clipBehavior: Clip.none,
                      children:
                          List.generate(_todos.length, (index) {
                            final todo = _todos[index];
                            final isEven = index.isEven;
                            final status = todo['status'] as String? ?? 'belum';
                            final todoId = todo['id_tugas'] as String;
                            final buktiFoto = todo['bukti_foto'] as String?;
                            final isUploadingThis = _uploadingTodoId == todoId;
                            final topOffset = index * 135.0;
                            final cardTextColor = isEven
                                ? Colors.white
                                : Colors.black87;
                            final cardTextColorSoft = isEven
                                ? Colors.white70
                                : Colors.black54;

                            return Positioned(
                              top: topOffset,
                              left: 0,
                              right: 0,
                              child: Container(
                                constraints: const BoxConstraints(
                                  minHeight: 130,
                                ),
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: isEven ? brown : teal,
                                  borderRadius: BorderRadius.circular(32),
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black.withValues(alpha: 0.1),
                                      blurRadius: 10,
                                      offset: const Offset(0, 3),
                                    ),
                                  ],
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Container(
                                          width: 36,
                                          height: 36,
                                          decoration: BoxDecoration(
                                            color: Colors.white,
                                            borderRadius: BorderRadius.circular(
                                              11,
                                            ),
                                          ),
                                          clipBehavior: Clip.antiAlias,
                                          child: _buildTodoIcon(),
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                '${_categoryLabel(todo['kategori'] as String?)} · ${_statusLabel(status)}',
                                                style: GoogleFonts.kanit(
                                                  fontSize: 9,
                                                  color: cardTextColorSoft,
                                                ),
                                              ),
                                              const SizedBox(height: 3),
                                              Text(
                                                todo['judul'] as String? ?? '',
                                                style: GoogleFonts.kanit(
                                                  fontSize: 12,
                                                  fontWeight: FontWeight.w700,
                                                  color: cardTextColor,
                                                ),
                                              ),
                                              const SizedBox(height: 2),
                                              Text(
                                                'todo.created_by'.tr(
                                                  namedArgs: {
                                                    'name': _creatorName(todo),
                                                    'date': _formattedDate(
                                                      todo['created_at'],
                                                    ),
                                                  },
                                                ),
                                                style: GoogleFonts.kanit(
                                                  fontSize: 8.5,
                                                  color: cardTextColorSoft,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        if (_isParent)
                                          GestureDetector(
                                            onTap: () =>
                                                _showEditTodoDialog(todo),
                                            child: Container(
                                              padding: const EdgeInsets.all(4),
                                              decoration: BoxDecoration(
                                                color: cardTextColor
                                                    .withValues(alpha: 0.15),
                                                borderRadius:
                                                    BorderRadius.circular(7),
                                              ),
                                              child: Icon(
                                                Icons.edit_rounded,
                                                size: 11,
                                                color: cardTextColor,
                                              ),
                                            ),
                                          ),
                                        if (_isParent) ...[
                                          const SizedBox(width: 6),
                                          GestureDetector(
                                            onTap: () => _deleteTodo(todoId),
                                            child: Container(
                                              padding: const EdgeInsets.all(4),
                                              decoration: BoxDecoration(
                                                color: Colors.red.withValues(
                                                  alpha: 0.15,
                                                ),
                                                borderRadius:
                                                    BorderRadius.circular(7),
                                              ),
                                              child: Icon(
                                                Icons.delete_outline_rounded,
                                                size: 11,
                                                color: Colors.redAccent,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                    if ((todo['deskripsi_tugas'] as String?)
                                            ?.isNotEmpty ==
                                        true) ...[
                                      const SizedBox(height: 8),
                                      Text(
                                        todo['deskripsi_tugas'] as String,
                                        style: GoogleFonts.kanit(
                                          fontSize: 10,
                                          color: cardTextColorSoft,
                                        ),
                                      ),
                                    ],
                                    const SizedBox(height: 6),
                                    Row(
                                      children: [
                                        Icon(
                                          Icons.person_outline_rounded,
                                          size: 11,
                                          color: cardTextColorSoft,
                                        ),
                                        const SizedBox(width: 3),
                                        Text(
                                          'todo.assigned_to'.tr(
                                            namedArgs: {
                                              'name': _assignedName(todo),
                                            },
                                          ),
                                          style: GoogleFonts.kanit(
                                            fontSize: 9,
                                            color: cardTextColorSoft,
                                          ),
                                        ),
                                      ],
                                    ),
                                    if (buktiFoto != null) ...[
                                      const SizedBox(height: 8),
                                      GestureDetector(
                                        onTap: () => _viewProofPhoto(buktiFoto),
                                        child: Row(
                                          children: [
                                            ClipRRect(
                                              borderRadius:
                                                  BorderRadius.circular(8),
                                              child: Image.network(
                                                buktiFoto,
                                                width: 36,
                                                height: 36,
                                                fit: BoxFit.cover,
                                                errorBuilder:
                                                    (
                                                      context,
                                                      error,
                                                      stackTrace,
                                                    ) =>
                                                        const SizedBox.shrink(),
                                              ),
                                            ),
                                            const SizedBox(width: 6),
                                            Text(
                                              'todo.view_proof_photo'.tr(),
                                              style: GoogleFonts.kanit(
                                                fontSize: 9,
                                                fontWeight: FontWeight.w600,
                                                color: cardTextColor,
                                                decoration:
                                                    TextDecoration.underline,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                    const SizedBox(height: 8),
                                    Row(
                                      mainAxisAlignment: MainAxisAlignment.end,
                                      children: [
                                        if (!_isParent && status == 'belum')
                                          isUploadingThis
                                              ? SizedBox(
                                                  width: 16,
                                                  height: 16,
                                                  child:
                                                      CircularProgressIndicator(
                                                        strokeWidth: 1.5,
                                                        color: cardTextColor,
                                                      ),
                                                )
                                              : ElevatedButton(
                                                  onPressed: () =>
                                                      _submitProof(todoId),
                                                  style: ElevatedButton.styleFrom(
                                                    backgroundColor:
                                                        Colors.white,
                                                    minimumSize: const Size(
                                                      0,
                                                      26,
                                                    ),
                                                    padding:
                                                        const EdgeInsets.symmetric(
                                                          horizontal: 10,
                                                        ),
                                                  ),
                                                  child: Text(
                                                    'todo.submit_proof'.tr(),
                                                    style: GoogleFonts.kanit(
                                                      fontSize: 10,
                                                      color: brown,
                                                    ),
                                                  ),
                                                ),
                                        if (_isParent &&
                                            status == 'menunggu_verifikasi')
                                          ElevatedButton(
                                            onPressed: () =>
                                                _verifyTodo(todoId),
                                            style: ElevatedButton.styleFrom(
                                              backgroundColor: Colors.white,
                                              minimumSize: const Size(0, 26),
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 10,
                                                  ),
                                            ),
                                            child: Text(
                                              'todo.verify'.tr(),
                                              style: GoogleFonts.kanit(
                                                fontSize: 10,
                                                color: brown,
                                              ),
                                            ),
                                          ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            );
                          })..add(
                            SizedBox(
                              width: double.infinity,
                              height: _todos.length * 135 + 140,
                            ),
                          ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}
