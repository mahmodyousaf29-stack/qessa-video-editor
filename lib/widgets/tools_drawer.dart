import 'package:material_ui/material_ui.dart';
import '../models/editor_models.dart';
import '../services/app_settings.dart';
import '../state/editor_controller.dart';
import '../theme/app_theme.dart';

class ToolsDrawer extends StatefulWidget {
  const ToolsDrawer({super.key, required this.controller});

  final EditorController controller;

  @override
  State<ToolsDrawer> createState() => _ToolsDrawerState();
}

class _ToolsDrawerState extends State<ToolsDrawer> with SingleTickerProviderStateMixin {
  late final TabController _tabCtrl;
  final TextEditingController _captionInputCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(length: 6, vsync: this);
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    _captionInputCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.border),
      ),
      child: Column(
        children: [
          TabBar(
            controller: _tabCtrl,
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            indicatorColor: AppTheme.primary,
            labelColor: AppTheme.textPrimary,
            unselectedLabelColor: AppTheme.textSecondary,
            labelStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
            tabs: const [
              Tab(text: 'تأثيرات'),
              Tab(text: 'انتقالات'),
              Tab(text: 'كابشن'),
              Tab(text: 'موشن جرافيك'),
              Tab(text: 'صوت وموسيقى'),
              Tab(text: 'تعديل يدوي'),
            ],
          ),
          const Divider(height: 1),
          Expanded(
            child: TabBarView(
              controller: _tabCtrl,
              children: [
                _buildAssetGrid(
                  EditFastCatalog.videoEffects,
                  onTap: (item) => widget.controller.applyFilterToAllVideos(item.name),
                  actionHint: 'اضغط لتطبيق الفلتر مجاناً',
                ),
                _buildAssetGrid(
                  EditFastCatalog.transitions,
                  onTap: (item) => widget.controller.applyTransitionToSelected(item.name),
                  actionHint: 'اضغط لإضافة الانتقال للمقطع',
                ),
                _buildCaptionsTab(),
                _buildAssetGrid(
                  EditFastCatalog.motionGraphics,
                  onTap: (item) => widget.controller.addMotionGraphic(item.name),
                  actionHint: 'اضغط لإضافة القالب للتايم لاين',
                ),
                _buildAssetGrid(
                  EditFastCatalog.soundAssets,
                  onTap: (item) => widget.controller.addAudioClip(item.name),
                  actionHint: 'اضغط لإضافة الصوت للتايم لاين',
                ),
                _buildManualControlsTab(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAssetGrid(
    List<AssetCatalogItem> items, {
    required ValueChanged<AssetCatalogItem> onTap,
    required String actionHint,
  }) {
    return ListView(
      padding: const EdgeInsets.all(10),
      children: [
        Text(actionHint, style: const TextStyle(fontSize: 11, color: AppTheme.textMuted)),
        const SizedBox(height: 8),
        ...items.map(
          (item) => Card(
            margin: const EdgeInsets.only(bottom: 8),
            child: ListTile(
              dense: true,
              leading: CircleAvatar(
                backgroundColor: item.previewColor.withValues(alpha: 0.2),
                child: Icon(item.icon, color: item.previewColor, size: 18),
              ),
              title: Text(item.name, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
              subtitle: Text('${item.category} • مجاني', style: const TextStyle(fontSize: 11, color: AppTheme.accentGreen)),
              trailing: const Icon(Icons.add_circle_outline_rounded, color: AppTheme.primaryLight),
              onTap: () {
                onTap(item);
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('تمت إضافة: ${item.name}'),
                    duration: const Duration(seconds: 1),
                  ),
                );
              },
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildCaptionsTab() {
    final selected = widget.controller.selectedClip;
    final selectedCaption = selected != null && selected.trackType == TrackType.caption
        ? selected
        : null;
    return ListView(
      padding: const EdgeInsets.all(10),
      children: [
        FilledButton.icon(
          onPressed: widget.controller.isCaptioning
              ? null
              : () async {
                  final messenger = ScaffoldMessenger.of(context);
                  final message = await widget.controller.autoCaptions();
                  messenger.showSnackBar(
                    SnackBar(content: Text(message), duration: const Duration(seconds: 6)),
                  );
                },
          icon: const Icon(Icons.auto_awesome, size: 16),
          label: Text(
            widget.controller.isCaptioning
                ? 'بحلل الصوت...'
                : 'كابشن تلقائي من الصوت',
            style: const TextStyle(fontSize: 12.5),
          ),
        ),
        Row(
          children: [
            const Expanded(
              child: Text(
                'بيحتاج مفتاح Groq مجاني + نت. مش بيخمّن كلام.',
                style: TextStyle(fontSize: 10.5, color: AppTheme.textMuted),
              ),
            ),
            TextButton(
              onPressed: () => _showCaptionKeyDialog(context),
              child: const Text('مفتاح الكابشن', style: TextStyle(fontSize: 11)),
            ),
          ],
        ),
        const Divider(),
        if (selectedCaption != null) ...[
          Text(
            'تعديل الكابشن المحدد',
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 6),
          TextFormField(
            key: ValueKey(selectedCaption.id),
            initialValue: selectedCaption.captionText ?? selectedCaption.title,
            style: const TextStyle(fontSize: 12.5),
            maxLines: 2,
            decoration: const InputDecoration(
              hintText: 'نص الكابشن',
              contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            ),
            onFieldSubmitted: (value) => widget.controller.updateSelectedClip(
              captionText: value.trim().isEmpty ? null : value.trim(),
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'اكتب ودوس Enter — التعديل بيتحفظ في التايم لاين وفي التصدير.',
            style: TextStyle(fontSize: 10.5, color: AppTheme.textMuted),
          ),
          const Divider(),
        ],
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _captionInputCtrl,
                style: const TextStyle(fontSize: 12.5),
                decoration: const InputDecoration(
                  hintText: 'اكتب نص الكابشن...',
                  contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                ),
              ),
            ),
            const SizedBox(width: 8),
            FilledButton(
              onPressed: () {
                final text = _captionInputCtrl.text.trim();
                if (text.isEmpty) return;
                widget.controller.addCaptionClip(text);
                _captionInputCtrl.clear();
              },
              child: const Text('إضافة'),
            ),
          ],
        ),
        const SizedBox(height: 10),
        ...EditFastCatalog.captionStyles.map(
          (style) => Card(
            margin: const EdgeInsets.only(bottom: 8),
            child: ListTile(
              dense: true,
              leading: Icon(style.icon, color: style.previewColor),
              title: Text(style.name, style: const TextStyle(fontSize: 13)),
              subtitle: Text(style.category, style: const TextStyle(fontSize: 11)),
              trailing: const Text('تطبيق', style: TextStyle(color: AppTheme.primaryLight, fontSize: 12)),
              onTap: () => widget.controller.updateSelectedClip(captionStyle: style.name),
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _showCaptionKeyDialog(BuildContext context) async {
    final existing = await AppSettings.groqKey();
    final controller = TextEditingController(text: existing ?? '');
    if (!context.mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.surface,
        title: const Text('مفتاح الكابشن (Groq)', style: TextStyle(fontSize: 15)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'اعمل مفتاح مجاني من console.groq.com والصقه هنا. بيتحفظ على جهازك '
              'ومش بيتبعت لحاجة غير خدمة الكابشن نفسها.',
              style: TextStyle(fontSize: 11.5, height: 1.5),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: controller,
              obscureText: true,
              style: const TextStyle(fontSize: 12.5),
              decoration: const InputDecoration(labelText: 'gsk_...'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () async {
              await AppSettings.setGroqKey(controller.text);
              if (ctx.mounted) Navigator.of(ctx).pop();
            },
            child: const Text('حفظ'),
          ),
        ],
      ),
    );
  }

  Widget _buildManualControlsTab() {
    final clip = widget.controller.selectedClip;
    if (clip == null) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(16),
          child: Text(
            'اختر أي مقطع من التايم لاين لتعديل السرعة والصوت والفلاتر يدوياً',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppTheme.textSecondary, fontSize: 12.5),
          ),
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        Text(
          'المقطع المحدد: ${clip.title}',
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
        ),
        const SizedBox(height: 12),
        Text('السرعة: ${clip.speed.toStringAsFixed(2)}x', style: const TextStyle(fontSize: 12)),
        Slider(
          value: clip.speed.clamp(0.5, 3.0),
          min: 0.5,
          max: 3.0,
          divisions: 10,
          onChanged: (v) => widget.controller.updateSelectedClip(speed: v),
        ),
        SwitchListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          title: const Text('عكس المقطع (Reverse)', style: TextStyle(fontSize: 12.5)),
          subtitle: const Text(
            'بيتعمل وقت التصدير على الكمبيوتر',
            style: TextStyle(fontSize: 10.5),
          ),
          value: clip.reversed,
          onChanged: (_) => widget.controller.toggleSelectedReversed(),
        ),
        Text('مستوى الصوت: ${(clip.volume * 100).round()}%', style: const TextStyle(fontSize: 12)),
        Slider(
          value: clip.volume.clamp(0.0, 1.5),
          min: 0.0,
          max: 1.5,
          onChanged: (v) => widget.controller.updateSelectedClip(volume: v),
        ),
        SwitchListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          title: const Text('كتم الصوت (Mute)', style: TextStyle(fontSize: 12.5)),
          value: clip.isMuted,
          onChanged: (v) => widget.controller.updateSelectedClip(isMuted: v),
        ),
        SwitchListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          title: const Text('تحسين الصوت وعزل الضوضاء', style: TextStyle(fontSize: 12.5)),
          value: clip.voiceCleaned,
          onChanged: (v) => widget.controller.updateSelectedClip(voiceCleaned: v),
        ),
        SwitchListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          title: const Text('عزل الخلفية (Chroma Key)', style: TextStyle(fontSize: 12.5)),
          value: clip.chromaKeyEnabled,
          onChanged: (v) => widget.controller.updateSelectedClip(chromaKeyEnabled: v),
        ),
        SwitchListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          title: const Text('تثبيت اهتزاز الكاميرا', style: TextStyle(fontSize: 12.5)),
          value: clip.stabilized,
          onChanged: (v) => widget.controller.updateSelectedClip(stabilized: v),
        ),
      ],
    );
  }
}
