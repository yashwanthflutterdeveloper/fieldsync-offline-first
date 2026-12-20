import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import '../../../app/theme.dart';
import '../domain/visit.dart';
import '../application/providers.dart';
import 'common.dart';

class NewVisit extends ConsumerStatefulWidget {
  const NewVisit({super.key});
  @override
  ConsumerState<NewVisit> createState() => _NewVisitState();
}

class _NewVisitState extends ConsumerState<NewVisit> {
  final name = TextEditingController(), notes = TextEditingController();
  final key = GlobalKey<FormState>();
  bool leaving = false, attempted = false;
  @override
  void dispose() {
    name.dispose();
    notes.dispose();
    super.dispose();
  }

  Future<void> leave(VisitFormModel m) async {
    if (m.busy || leaving) {
      return;
    }
    if (name.text.trim().isNotEmpty ||
        notes.text.trim().isNotEmpty ||
        m.outcome != null ||
        m.photo != null) {
      final discard = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('Discard this visit?'),
          content: const Text(
            'Your unsaved details and photo will be removed.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Keep editing'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Discard'),
            ),
          ],
        ),
      );
      if (discard != true || !mounted) {
        return;
      }
    }
    leaving = true;
    Navigator.pop(context);
  }

  Future<void> save(VisitFormModel m) async {
    setState(() => attempted = true);
    FocusScope.of(context).unfocus();
    if (!key.currentState!.validate() || m.outcome == null) {
      return;
    }
    if (await m.save(name.text, notes.text) && mounted) {
      leaving = true;
      Navigator.pop(context, true);
    }
  }

  Future<void> photo(VisitFormModel m) async {
    FocusScope.of(context).unfocus();
    final result = await sheet<int>(context, 'Shop-front photo', [
      for (final (value, icon, label) in [
        (0, Icons.photo_camera_outlined, 'Take photo'),
        (1, Icons.image_outlined, 'Choose from gallery'),
        if (m.photo != null) (2, Icons.delete_outline, 'Remove photo'),
      ])
        ListTile(
          leading: Icon(icon),
          title: Text(label),
          onTap: () => Navigator.pop(context, value),
        ),
    ]);
    if (result != null && mounted) {
      await m.pick([ImageSource.camera, ImageSource.gallery, null][result]);
    }
  }

  @override
  Widget build(BuildContext context) {
    final m = ref.watch(form);
    final p = context.colors;
    Widget label(String text) => Padding(
      padding: const EdgeInsets.only(bottom: 9),
      child: Text(text, style: context.type.titleMedium),
    );
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) {
          leave(m);
        }
      },
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(
            tooltip: 'Back',
            icon: const Icon(Icons.arrow_back_rounded),
            onPressed: () => leave(m),
          ),
          title: Text('New Visit', style: context.type.headlineMedium),
        ),
        bottomNavigationBar: BottomAction(
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (m.error != null)
                Text(m.error!, style: TextStyle(color: p.danger)),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: m.busy ? null : () => save(m),
                  icon: const Icon(Icons.check_rounded),
                  label: Text(m.busy ? 'Working…' : 'Save Visit'),
                ),
              ),
            ],
          ),
        ),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 650),
            child: AbsorbPointer(
              absorbing: m.busy,
              child: Form(
                key: key,
                child: ListView(
                  key: const Key('editor'),
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
                  children: [
                    if (!ref.watch(connected)) const Offline(),
                    label('Shop name *'),
                    TextFormField(
                      key: const Key('shop'),
                      controller: name,
                      autovalidateMode: AutovalidateMode.onUserInteraction,
                      maxLength: 100,
                      textCapitalization: TextCapitalization.words,
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(
                        hintText: 'Enter shop name',
                        counterText: '',
                        prefixIcon: Icon(Icons.storefront_outlined),
                      ),
                      validator: (v) => v!.trim().isEmpty
                          ? 'Enter a shop name'
                          : v.trim().runes.length > 100
                          ? 'Use at most 100 characters'
                          : null,
                    ),
                    const SizedBox(height: 20),
                    label('Visit outcome *'),
                    for (final o in VisitOutcome.values)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Semantics(
                          selected: m.outcome == o,
                          button: true,
                          child: Material(
                            color: m.outcome == o ? p.tint : p.surface,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                              side: BorderSide(
                                color: m.outcome == o ? p.primary : p.border,
                              ),
                            ),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(14),
                              onTap: () {
                                FocusScope.of(context).unfocus();
                                m.choose(o);
                              },
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 13,
                                ),
                                child: Row(
                                  children: [
                                    Icon(
                                      [
                                        Icons.task_alt,
                                        Icons.event_repeat_outlined,
                                        Icons.lock_clock_outlined,
                                        Icons.do_not_disturb_alt,
                                      ][o.index],
                                      size: 21,
                                      color: [
                                        p.success,
                                        p.blue,
                                        p.amber,
                                        p.muted,
                                      ][o.index],
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Text(
                                        o.label,
                                        style: const TextStyle(
                                          fontSize: 15,
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                    ),
                                    Icon(
                                      m.outcome == o
                                          ? Icons.radio_button_checked
                                          : Icons.radio_button_off,
                                      size: 21,
                                      color: m.outcome == o
                                          ? p.primary
                                          : p.muted,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    if (attempted && m.outcome == null)
                      Text(
                        'Choose an outcome',
                        style: TextStyle(color: p.danger),
                      ),
                    const SizedBox(height: 12),
                    label('Notes (optional)'),
                    TextFormField(
                      controller: notes,
                      maxLines: 3,
                      maxLength: 500,
                      validator: (v) => v!.trim().runes.length > 500
                          ? 'Use at most 500 characters'
                          : null,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: const InputDecoration(
                        hintText: 'Add details about this visit…',
                      ),
                    ),
                    label('Shop-front photo (optional)'),
                    if (m.photo != null) Thumbnail(m.photo, size: 190),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(48, 52),
                      ),
                      onPressed: () => photo(m),
                      icon: const Icon(Icons.add_a_photo_outlined),
                      label: Text(
                        m.photo == null
                            ? 'Add photo'
                            : 'Replace or remove photo',
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
