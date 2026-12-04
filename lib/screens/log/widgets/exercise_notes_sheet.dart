import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../database/app_database.dart';
import '../../../providers/database_provider.dart';
import '../../../widgets/ui/ui.dart';

class ExerciseNotesSheet extends ConsumerStatefulWidget {
  final int exerciseId;
  final String exerciseName;

  const ExerciseNotesSheet({
    super.key,
    required this.exerciseId,
    required this.exerciseName,
  });

  @override
  ConsumerState<ExerciseNotesSheet> createState() => _ExerciseNotesSheetState();
}

class _ExerciseNotesSheetState extends ConsumerState<ExerciseNotesSheet> {
  final _controller = TextEditingController();
  final _dateFormat = DateFormat.yMMMd().add_jm();
  List<ExerciseNote> _notes = [];
  bool _loading = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _loadNotes();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _loadNotes() async {
    final notes = await ref
        .read(databaseProvider)
        .exerciseNotesDao
        .getNotesForExercise(widget.exerciseId);
    if (mounted) {
      setState(() {
        _notes = notes;
        _loading = false;
      });
    }
  }

  Future<void> _saveNote() async {
    final text = _controller.text.trim();
    if (text.isEmpty || _saving) return;
    setState(() => _saving = true);
    await ref
        .read(databaseProvider)
        .exerciseNotesDao
        .addNote(widget.exerciseId, text);
    _controller.clear();
    await _loadNotes();
    if (mounted) setState(() => _saving = false);
  }

  Future<void> _deleteNote(ExerciseNote note) async {
    final confirmed = await showAppConfirm(
      context,
      title: 'Delete note?',
      message: 'This note will be permanently removed.',
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (confirmed != true) return;
    await ref.read(databaseProvider).exerciseNotesDao.deleteNote(note.id);
    await _loadNotes();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.type;

    return AppSheet(
      title: 'Exercise notes',
      subtitle: widget.exerciseName,
      primary: PrimaryButton(
        label: _saving ? 'Saving…' : 'Save note',
        onPressed: _saving ? null : _saveNote,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _controller,
            minLines: 2,
            maxLines: 4,
            textCapitalization: TextCapitalization.sentences,
            style: t.body,
            decoration: const InputDecoration(
              hintText: 'Add a note for next time',
            ),
            onSubmitted: (_) => _saveNote(),
          ),
          const SizedBox(height: AppSpace.lg),
          const GroupLabel('Previous notes'),
          if (_loading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: AppSpace.xl),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_notes.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: 4,
                vertical: AppSpace.sm,
              ),
              child: Text('No notes yet.', style: t.meta),
            )
          else
            for (var i = 0; i < _notes.length; i++) ...[
              if (i > 0) Divider(color: c.divider),
              _NoteRow(
                note: _notes[i],
                date: _dateFormat.format(_notes[i].createdAt),
                onDelete: () => _deleteNote(_notes[i]),
              ),
            ],
        ],
      ),
    );
  }
}

/// One saved note: the text, its date in `meta`, and a quiet delete.
class _NoteRow extends StatelessWidget {
  final ExerciseNote note;
  final String date;
  final VoidCallback onDelete;

  const _NoteRow({
    required this.note,
    required this.date,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    return Padding(
      padding: const EdgeInsets.only(
        left: 4,
        top: AppSpace.xs,
        bottom: AppSpace.xs,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(top: AppSpace.sm),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(note.note, style: t.body),
                  const SizedBox(height: 2),
                  Text(date, style: t.meta),
                ],
              ),
            ),
          ),
          IconAction.bare(
            icon: Icons.delete_outline_rounded,
            tooltip: 'Delete note',
            onPressed: onDelete,
          ),
        ],
      ),
    );
  }
}
