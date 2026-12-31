import 'dart:async';
import 'package:material_ui/material_ui.dart';
import '../models/editor_models.dart';
import '../services/ai_command_engine.dart';

class EditorController extends ChangeNotifier {
  EditorController() {
    _initSampleProjects();
  }

  final List<VideoProject> _projects = [];
  VideoProject? _activeProject;

  final List<VideoProject> _undoStack = [];
  final List<VideoProject> _redoStack = [];

  final List<ChatMessage> _chatMessages = [];

  double _currentTimeSec = 0.0;
  bool _isPlaying = false;
  Timer? _playTimer;
  double _pixelsPerSecond = 38.0;
  String? _selectedClipId;

  bool _isExporting = false;
  double _exportProgress = 0.0;

  List<VideoProject> get projects => List.unmodifiable(_projects);
  VideoProject? get activeProject => _activeProject;
  List<ChatMessage> get chatMessages => List.unmodifiable(_chatMessages);
  double get currentTimeSec => _currentTimeSec;
  bool get isPlaying => _isPlaying;
  double get pixelsPerSecond => _pixelsPerSecond;
  String? get selectedClipId => _selectedClipId;
  bool get canUndo => _undoStack.isNotEmpty;
  bool get canRedo => _redoStack.isNotEmpty;
  bool get isExporting => _isExporting;
  double get exportProgress => _exportProgress;

  TimelineClip? get selectedClip {
    if (_activeProject == null || _selectedClipId == null) return null;
    for (final c in _activeProject!.clips) {
      if (c.id == _selectedClipId) return c;
    }
    return null;
  }

  void _initSampleProjects() {
    final now = DateTime.now();
    _projects.addAll([
      VideoProject(
        id: 'proj_demo_1',
        title: 'فيديو ريلز - تجربة الذكاء الاصطناعي',
        aspectRatio: AspectRatioPreset.vertical9x16,
        updatedAt: now,
        clips: const [
          TimelineClip(
            id: 'v1',
            title: 'مقدمة المتحدث',
            trackType: TrackType.video,
            startSec: 0.0,
            durationSec: 4.5,
          ),
          TimelineClip(
            id: 's1',
            title: 'فترة صمت',
            trackType: TrackType.video,
            startSec: 4.5,
            durationSec: 1.5,
            isSilence: true,
          ),
          TimelineClip(
            id: 'v2',
            title: 'الشرح الرئيسي',
            trackType: TrackType.video,
            startSec: 6.0,
            durationSec: 6.0,
          ),
          TimelineClip(
            id: 'v3',
            title: 'الخاتمة',
            trackType: TrackType.video,
            startSec: 12.0,
            durationSec: 3.5,
          ),
        ],
      ),
      VideoProject(
        id: 'proj_demo_2',
        title: 'مراجعة منتج - يوتيوب',
        aspectRatio: AspectRatioPreset.horizontal16x9,
        updatedAt: now.subtract(const Duration(hours: 3)),
        clips: const [
          TimelineClip(
            id: 'yt1',
            title: 'فتح الصندوق',
            trackType: TrackType.video,
            startSec: 0.0,
            durationSec: 8.0,
            filterName: 'سينمائي دافئ',
          ),
          TimelineClip(
            id: 'yt_cap1',
            title: 'كابشن 1',
            trackType: TrackType.caption,
            startSec: 0.5,
            durationSec: 3.5,
            captionText: 'مراجعة كاملة لأحدث جهاز في السوق',
          ),
        ],
      ),
    ]);
  }

  VideoProject createNewProject({
    required String title,
    AspectRatioPreset aspectRatio = AspectRatioPreset.vertical9x16,
    String? sourceFilePath,
  }) {
    final project = VideoProject(
      id: 'proj_${DateTime.now().millisecondsSinceEpoch}',
      title: title,
      aspectRatio: aspectRatio,
      updatedAt: DateTime.now(),
      sourceFilePath: sourceFilePath,
      clips: [
        TimelineClip(
          id: 'v_${DateTime.now().millisecondsSinceEpoch}',
          title: 'المقطع الأساسي',
          trackType: TrackType.video,
          startSec: 0.0,
          durationSec: 6.0,
        ),
        TimelineClip(
          id: 'sil_${DateTime.now().millisecondsSinceEpoch + 1}',
          title: 'سكتة (صمت)',
          trackType: TrackType.video,
          startSec: 6.0,
          durationSec: 1.5,
          isSilence: true,
        ),
        TimelineClip(
          id: 'v2_${DateTime.now().millisecondsSinceEpoch + 2}',
          title: 'الجزء الثاني',
          trackType: TrackType.video,
          startSec: 7.5,
          durationSec: 5.5,
        ),
      ],
    );
    _projects.insert(0, project);
    openProject(project);
    return project;
  }

  void openProject(VideoProject project) {
    pause();
    _activeProject = project;
    _undoStack.clear();
    _redoStack.clear();
    _currentTimeSec = 0.0;
    _selectedClipId = project.clips.isNotEmpty ? project.clips.first.id : null;
    _chatMessages
      ..clear()
      ..add(
        ChatMessage(
          id: 'welcome',
          isUser: false,
          text:
              'أهلاً بك في **قصة**! كل الأدوات والذكاء الاصطناعي مجانية 100% هنا.\nاكتب لي التعديل اللي عايزه (مثلاً: "شيل السكتات وضيف كابشن") أو اختار من الأزرار السريعة بالأسفل.',
          timestamp: DateTime.now(),
        ),
      );
    notifyListeners();
  }

  void deleteProject(String projectId) {
    _projects.removeWhere((p) => p.id == projectId);
    if (_activeProject?.id == projectId) {
      _activeProject = null;
    }
    notifyListeners();
  }

  void _commitProjectChange(VideoProject updated) {
    if (_activeProject != null) {
      _undoStack.add(_activeProject!);
      if (_undoStack.length > 30) _undoStack.removeAt(0);
      _redoStack.clear();
    }
    _activeProject = updated;
    final idx = _projects.indexWhere((p) => p.id == updated.id);
    if (idx != -1) {
      _projects[idx] = updated;
    }
    notifyListeners();
  }

  void undo() {
    if (_undoStack.isEmpty || _activeProject == null) return;
    _redoStack.add(_activeProject!);
    _activeProject = _undoStack.removeLast();
    final idx = _projects.indexWhere((p) => p.id == _activeProject!.id);
    if (idx != -1) _projects[idx] = _activeProject!;
    notifyListeners();
  }

  void redo() {
    if (_redoStack.isEmpty || _activeProject == null) return;
    _undoStack.add(_activeProject!);
    _activeProject = _redoStack.removeLast();
    final idx = _projects.indexWhere((p) => p.id == _activeProject!.id);
    if (idx != -1) _projects[idx] = _activeProject!;
    notifyListeners();
  }

  void togglePlay() {
    if (_isPlaying) {
      pause();
    } else {
      play();
    }
  }

  void play() {
    if (_activeProject == null || _isPlaying) return;
    _isPlaying = true;
    _playTimer = Timer.periodic(const Duration(milliseconds: 50), (_) {
      if (_activeProject == null) {
        pause();
        return;
      }
      _currentTimeSec += 0.05;
      if (_currentTimeSec >= _activeProject!.totalDurationSec) {
        _currentTimeSec = 0.0;
      }
      notifyListeners();
    });
    notifyListeners();
  }

  void pause() {
    _isPlaying = false;
    _playTimer?.cancel();
    _playTimer = null;
    notifyListeners();
  }

  void seek(double sec) {
    if (_activeProject == null) return;
    _currentTimeSec = sec.clamp(0.0, _activeProject!.totalDurationSec);
    notifyListeners();
  }

  void setZoom(double pps) {
    _pixelsPerSecond = pps.clamp(18.0, 90.0);
    notifyListeners();
  }

  void selectClip(String? clipId) {
    _selectedClipId = clipId;
    notifyListeners();
  }

  void setAspectRatio(AspectRatioPreset ratio) {
    if (_activeProject == null) return;
    _commitProjectChange(_activeProject!.copyWith(
      aspectRatio: ratio,
      updatedAt: DateTime.now(),
    ));
  }

  void splitSelectedOrAtPlayhead() {
    if (_activeProject == null) return;
    final clips = List<TimelineClip>.from(_activeProject!.clips);
    final idx = clips.indexWhere((c) =>
        (c.id == _selectedClipId || _selectedClipId == null) &&
        _currentTimeSec > c.startSec + 0.2 &&
        _currentTimeSec < c.endSec - 0.2);

    if (idx == -1) return;
    final target = clips[idx];
    final firstDur = _currentTimeSec - target.startSec;
    final secondDur = target.endSec - _currentTimeSec;

    final firstHalf = target.copyWith(
      durationSec: firstDur,
      title: '${target.title} (1)',
    );
    final secondHalf = target.copyWith(
      id: '${target.id}_split_${DateTime.now().millisecondsSinceEpoch}',
      startSec: _currentTimeSec,
      durationSec: secondDur,
      title: '${target.title} (2)',
    );

    clips.removeAt(idx);
    clips.insert(idx, firstHalf);
    clips.insert(idx + 1, secondHalf);
    _selectedClipId = secondHalf.id;
    _commitProjectChange(_activeProject!.copyWith(clips: clips, updatedAt: DateTime.now()));
  }

  void deleteSelectedClip() {
    if (_activeProject == null || _selectedClipId == null) return;
    final clips = _activeProject!.clips.where((c) => c.id != _selectedClipId).toList();
    _selectedClipId = null;
    _commitProjectChange(_activeProject!.copyWith(clips: clips, updatedAt: DateTime.now()));
  }

  void updateSelectedClip({
    double? speed,
    double? volume,
    bool? isMuted,
    String? filterName,
    String? transitionName,
    String? captionText,
    String? captionStyle,
    bool? voiceCleaned,
    bool? chromaKeyEnabled,
    bool? stabilized,
  }) {
    if (_activeProject == null || _selectedClipId == null) return;
    final clips = _activeProject!.clips.map((c) {
      if (c.id != _selectedClipId) return c;
      return c.copyWith(
        speed: speed,
        volume: volume,
        isMuted: isMuted,
        filterName: filterName,
        transitionName: transitionName,
        captionText: captionText,
        captionStyle: captionStyle,
        voiceCleaned: voiceCleaned,
        chromaKeyEnabled: chromaKeyEnabled,
        stabilized: stabilized,
      );
    }).toList();
    _commitProjectChange(_activeProject!.copyWith(clips: clips, updatedAt: DateTime.now()));
  }

  void applyFilterToAllVideos(String filterName) {
    if (_activeProject == null) return;
    final clips = _activeProject!.clips
        .map((c) => c.trackType == TrackType.video ? c.copyWith(filterName: filterName) : c)
        .toList();
    _commitProjectChange(_activeProject!.copyWith(clips: clips, updatedAt: DateTime.now()));
  }

  void applyTransitionToSelected(String transitionName) {
    if (_activeProject == null) return;
    if (_selectedClipId != null) {
      updateSelectedClip(transitionName: transitionName);
    } else if (_activeProject!.clips.isNotEmpty) {
      _selectedClipId = _activeProject!.clips.first.id;
      updateSelectedClip(transitionName: transitionName);
    }
  }

  void addCaptionClip(String text, {String style = 'عصري جريء'}) {
    if (_activeProject == null) return;
    final id = 'cap_${DateTime.now().millisecondsSinceEpoch}';
    final newClip = TimelineClip(
      id: id,
      title: text.length > 14 ? '${text.substring(0, 14)}...' : text,
      trackType: TrackType.caption,
      startSec: _currentTimeSec,
      durationSec: 3.0,
      captionText: text,
      captionStyle: style,
    );
    final clips = [..._activeProject!.clips, newClip];
    _selectedClipId = id;
    _commitProjectChange(_activeProject!.copyWith(clips: clips, updatedAt: DateTime.now()));
  }

  void addMotionGraphic(String templateName) {
    if (_activeProject == null) return;
    final id = 'mg_${DateTime.now().millisecondsSinceEpoch}';
    final newClip = TimelineClip(
      id: id,
      title: templateName,
      trackType: TrackType.motionGraphic,
      startSec: _currentTimeSec,
      durationSec: 3.0,
      motionTemplate: templateName,
    );
    final clips = [..._activeProject!.clips, newClip];
    _selectedClipId = id;
    _commitProjectChange(_activeProject!.copyWith(clips: clips, updatedAt: DateTime.now()));
  }

  void addAudioClip(String title) {
    if (_activeProject == null) return;
    final id = 'aud_${DateTime.now().millisecondsSinceEpoch}';
    final newClip = TimelineClip(
      id: id,
      title: title,
      trackType: TrackType.audio,
      startSec: _currentTimeSec,
      durationSec: 4.0,
      volume: 0.6,
    );
    final clips = [..._activeProject!.clips, newClip];
    _selectedClipId = id;
    _commitProjectChange(_activeProject!.copyWith(clips: clips, updatedAt: DateTime.now()));
  }

  void sendAiCommand(String prompt) {
    if (_activeProject == null || prompt.trim().isEmpty) return;
    _chatMessages.add(
      ChatMessage(
        id: 'u_${DateTime.now().millisecondsSinceEpoch}',
        isUser: true,
        text: prompt.trim(),
        timestamp: DateTime.now(),
      ),
    );

    final result = AiCommandEngine.executeCommand(_activeProject!, prompt);
    if (result.appliedActions.isNotEmpty) {
      _commitProjectChange(result.updatedProject);
    }

    _chatMessages.add(
      ChatMessage(
        id: 'ai_${DateTime.now().millisecondsSinceEpoch + 1}',
        isUser: false,
        text: result.replyText,
        timestamp: DateTime.now(),
        appliedActions: result.appliedActions,
      ),
    );
    notifyListeners();
  }

  Future<void> startLocalExport({
    required String resolution,
    required int fps,
    required String format,
  }) async {
    if (_isExporting) return;
    _isExporting = true;
    _exportProgress = 0.0;
    notifyListeners();

    for (int i = 1; i <= 20; i++) {
      await Future.delayed(const Duration(milliseconds: 90));
      _exportProgress = i / 20.0;
      notifyListeners();
    }

    _isExporting = false;
    notifyListeners();
  }

  @override
  void dispose() {
    _playTimer?.cancel();
    super.dispose();
  }
}
