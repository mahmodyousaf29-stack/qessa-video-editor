import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

import '../media/audio_decoder.dart';
import '../media/loaded_media.dart';
import '../media/media_loader.dart';
import '../media/player_factory.dart';
import '../models/editor_models.dart';
import '../services/ai_command_engine.dart';
import '../services/app_settings.dart';
import '../services/caption_engine.dart';
import '../services/caption_font.dart';
import '../services/export_plan.dart';
import '../services/export_runner.dart';
import '../services/silence_detector.dart';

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
  Timer? _syncTimer;
  double _pixelsPerSecond = 38.0;
  String? _selectedClipId;

  bool _isExporting = false;
  double _exportProgress = 0.0;

  // ---- Media state -------------------------------------------------------
  VideoPlayerController? _player;
  LoadedMedia? _media;
  SilenceAnalysis? _analysis;
  String? _mediaError;
  String? _analysisError;
  bool _isAnalyzing = false;
  bool _hasAudioTrack = false;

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

  VideoPlayerController? get videoPlayer => _player;
  LoadedMedia? get media => _media;
  SilenceAnalysis? get analysis => _analysis;
  String? get mediaError => _mediaError;
  String? get analysisError => _analysisError;
  bool get isAnalyzing => _isAnalyzing;
  bool get hasAudioTrack => _hasAudioTrack;
  bool get hasVideo =>
      _player != null && _player!.value.isInitialized && _media != null;

  TimelineClip? get selectedClip {
    if (_activeProject == null || _selectedClipId == null) return null;
    for (final c in _activeProject!.clips) {
      if (c.id == _selectedClipId) return c;
    }
    return null;
  }

  List<TimelineClip> _videoClipsOf(VideoProject project) {
    final clips = project.clips
        .where((c) => c.trackType == TrackType.video)
        .toList()
      ..sort((a, b) => a.startSec.compareTo(b.startSec));
    return clips;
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

  // ---- Import ------------------------------------------------------------

  /// Opens the file picker, then loads the chosen video for real.
  Future<void> importVideo() async {
    final picked = await pickVideoFile();
    if (picked == null) return;
    await openMedia(picked);
  }

  /// Loads [picked] into the player, creates a project sized to its real
  /// duration, and starts the audio analysis.
  Future<void> openMedia(LoadedMedia picked) async {
    pause();
    _mediaError = null;
    _analysis = null;
    _analysisError = null;
    _hasAudioTrack = false;
    _media = picked;
    notifyListeners();

    await _disposePlayer();

    final player = createVideoController(picked);
    _player = player;
    player.addListener(_onPlayerChanged);

    try {
      await player.initialize();
    } catch (e) {
      _mediaError = 'مقدرتش أفتح الفيديو ده: $e';
      notifyListeners();
      return;
    }

    final durationSec = player.value.duration.inMilliseconds / 1000.0;
    if (durationSec <= 0) {
      _mediaError = 'الملف مفتوح لكن مدته صفر — يمكن يكون تالف.';
      notifyListeners();
      return;
    }

    final project = VideoProject(
      id: 'proj_${DateTime.now().millisecondsSinceEpoch}',
      title: picked.name,
      aspectRatio: _ratioFor(player.value.aspectRatio),
      updatedAt: DateTime.now(),
      sourceFilePath: picked.filePath ?? picked.name,
      clips: [
        TimelineClip(
          id: 'src_${DateTime.now().millisecondsSinceEpoch}',
          title: picked.name,
          trackType: TrackType.video,
          startSec: 0.0,
          durationSec: durationSec,
          sourceStartSec: 0.0,
        ),
      ],
    );
    _projects.insert(0, project);
    openProject(project);
    _postChat(
      'فتحت الفيديو: ${picked.name} — مدته الحقيقية ${durationSec.toStringAsFixed(1)} ثانية. '
      'ببدأ أحلل الصوت علشان ألاقي السكتات.',
      isUser: false,
    );
    notifyListeners();

    unawaited(analyzeSilences());
  }

  AspectRatioPreset _ratioFor(double videoRatio) {
    if (videoRatio <= 0) return AspectRatioPreset.vertical9x16;
    AspectRatioPreset best = AspectRatioPreset.values.first;
    var bestDelta = double.infinity;
    for (final preset in AspectRatioPreset.values) {
      final delta = (preset.ratio - videoRatio).abs();
      if (delta < bestDelta) {
        bestDelta = delta;
        best = preset;
      }
    }
    return best;
  }

  Future<void> _disposePlayer() async {
    final player = _player;
    _player = null;
    if (player != null) {
      player.removeListener(_onPlayerChanged);
      await player.dispose();
    }
  }

  void _onPlayerChanged() {
    if (_isPlaying) {
      _syncFromPlayer();
    } else {
      notifyListeners();
    }
  }

  // ---- Audio analysis ----------------------------------------------------

  /// Decodes the imported file's audio and finds the real silences in it.
  Future<void> analyzeSilences({bool announce = true}) async {
    final picked = _media;
    if (picked == null) {
      if (announce) {
        _postChat('استورد فيديو الأول علشان أقدر أحلل الصوت.', isUser: false);
      }
      return;
    }
    if (_isAnalyzing) return;

    _isAnalyzing = true;
    _analysisError = null;
    notifyListeners();

    try {
      final audio = await decodeAudioFromMedia(picked);
      final result = SilenceDetector.analyze(audio.samples, audio.sampleRate);
      _analysis = result;
      _hasAudioTrack = true;
      if (announce) {
        _postChat(
          result.silences.isEmpty
              ? 'حللت الصوت (${result.totalDurationSec.toStringAsFixed(1)} ثانية): '
                  'مفيش سكتات أطول من 0.35 ثانية.'
              : 'حللت الصوت: لقيت ${result.silences.length} سكتة '
                  'بمجموع ${result.silenceDurationSec.toStringAsFixed(1)} ثانية. '
                  'اكتب "شيل السكتات" وأنا أقصها من التايم لاين.',
          isUser: false,
        );
      }
    } on AudioDecodeException catch (e) {
      _analysisError = e.message;
      if (announce) {
        _postChat('تحليل الصوت مش متاح: ${e.message}', isUser: false);
      }
    } catch (e) {
      _analysisError = 'تحليل الصوت فشل: $e';
      if (announce) {
        _postChat(_analysisError!, isUser: false);
      }
    } finally {
      _isAnalyzing = false;
      notifyListeners();
    }
  }

  // ---- Projects ----------------------------------------------------------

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
      clips: const [],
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
          text: project.sourceFilePath == null
              ? 'أهلاً بك في **قصة**! المشروع ده تجريبي من غير فيديو — استورد فيديو من جهازك '
                  'علشان تشوفه بيتشغل هنا ويتحلل صوته بجد.'
              : 'المشروع مفتوح. اكتب التعديل اللي عايزه أو اختار من الأزرار السريعة.',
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

  // ---- Playback ----------------------------------------------------------

  void togglePlay() {
    if (_isPlaying) {
      pause();
    } else {
      play();
    }
  }

  void play() {
    final project = _activeProject;
    if (project == null || _isPlaying) return;
    _isPlaying = true;

    final player = _player;
    if (player != null && player.value.isInitialized) {
      if (_currentTimeSec >= project.totalDurationSec - 0.05) {
        _currentTimeSec = 0;
        final clips = _videoClipsOf(project);
        final first = clips.isEmpty ? null : clips.first;
        if (first != null) {
          player.seekTo(Duration(milliseconds: (first.sourceStartSec * 1000).round()));
        }
      }
      player.play();
      _syncTimer?.cancel();
      _syncTimer = Timer.periodic(
        const Duration(milliseconds: 50),
        (_) => _syncFromPlayer(),
      );
    } else {
      // Sample project without media: only the playhead can move.
      _playTimer?.cancel();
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
    }
    notifyListeners();
  }

  void pause() {
    _isPlaying = false;
    _playTimer?.cancel();
    _playTimer = null;
    _syncTimer?.cancel();
    _syncTimer = null;
    _player?.pause();
    notifyListeners();
  }

  /// Drives the playhead from the player's real position and skips the parts of
  /// the source that the edit cut out.
  void _syncFromPlayer() {
    final player = _player;
    final project = _activeProject;
    if (player == null || project == null || !player.value.isInitialized) return;

    final videoClips = _videoClipsOf(project);
    if (videoClips.isEmpty) return;

    final pos = player.value.position.inMilliseconds / 1000.0;
    TimelineClip? current;
    for (final clip in videoClips) {
      if (pos + 0.06 >= clip.sourceStartSec &&
          pos < clip.sourceStartSec + clip.durationSec) {
        current = clip;
        break;
      }
    }

    if (current == null) {
      TimelineClip? next;
      for (final clip in videoClips) {
        if (clip.sourceStartSec > pos) {
          next = clip;
          break;
        }
      }
      if (next != null) {
        player.seekTo(Duration(milliseconds: (next.sourceStartSec * 1000).round()));
      } else {
        _currentTimeSec = project.totalDurationSec;
        pause();
      }
      return;
    }

    final speed = current.speed <= 0 ? 1.0 : current.speed;
    final timelineTime =
        current.startSec + (pos - current.sourceStartSec) / speed;
    _currentTimeSec = timelineTime.clamp(0.0, project.totalDurationSec);
    if (_currentTimeSec >= project.totalDurationSec - 0.02) {
      _currentTimeSec = project.totalDurationSec;
      pause();
      return;
    }
    notifyListeners();
  }

  void seek(double sec) {
    final project = _activeProject;
    if (project == null) return;
    final target = sec.clamp(0.0, project.totalDurationSec);
    _currentTimeSec = target;

    final player = _player;
    if (player != null && player.value.isInitialized) {
      final videoClips = _videoClipsOf(project);
      TimelineClip? hit;
      for (final clip in videoClips) {
        if (target >= clip.startSec && target < clip.startSec + clip.durationSec) {
          hit = clip;
          break;
        }
      }
      hit ??= videoClips.isNotEmpty ? videoClips.last : null;
      if (hit != null) {
        final speed = hit.speed <= 0 ? 1.0 : hit.speed;
        final sourceTime = hit.sourceStartSec + (target - hit.startSec) * speed;
        player.seekTo(
          Duration(milliseconds: (sourceTime.clamp(0.0, 1e6) * 1000).round()),
        );
      }
    }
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
        c.trackType == TrackType.video &&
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
      sourceStartSec: target.sourceStartSec + firstDur,
      title: '${target.title} (2)',
    );

    clips.removeAt(idx);
    clips.insert(idx, firstHalf);
    clips.insert(idx + 1, secondHalf);
    _selectedClipId = secondHalf.id;
    _commitProjectChange(
      _activeProject!.copyWith(clips: clips, updatedAt: DateTime.now()),
    );
  }

  void deleteSelectedClip() {
    if (_activeProject == null || _selectedClipId == null) return;
    final removed = _activeProject!.clips.where((c) => c.id == _selectedClipId).toList();
    var clips = _activeProject!.clips.where((c) => c.id != _selectedClipId).toList();
    // Keep the video track contiguous after a delete.
    if (removed.isNotEmpty && removed.first.trackType == TrackType.video) {
      clips = _rippleVideoTrack(clips);
    }
    _selectedClipId = null;
    _commitProjectChange(
      _activeProject!.copyWith(clips: clips, updatedAt: DateTime.now()),
    );
  }

  List<TimelineClip> _rippleVideoTrack(List<TimelineClip> clips) {
    final videos = clips.where((c) => c.trackType == TrackType.video).toList()
      ..sort((a, b) => a.startSec.compareTo(b.startSec));
    double cursor = 0.0;
    final rebuilt = <TimelineClip>[];
    for (final clip in videos) {
      rebuilt.add(clip.copyWith(startSec: cursor));
      cursor += clip.durationSec;
    }
    return [
      ...rebuilt,
      ...clips.where((c) => c.trackType != TrackType.video),
    ];
  }

  void updateSelectedClip({
    double? speed,
    double? volume,
    bool? isMuted,
    String? filterName,
    String? transitionName,
    String? captionText,
    String? captionStyle,
    bool? reversed,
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
        reversed: reversed,
        voiceCleaned: voiceCleaned,
        chromaKeyEnabled: chromaKeyEnabled,
        stabilized: stabilized,
      );
    }).toList();
    _commitProjectChange(
      _activeProject!.copyWith(clips: clips, updatedAt: DateTime.now()),
    );
  }

  void applyFilterToAllVideos(String filterName) {
    if (_activeProject == null) return;
    final clips = _activeProject!.clips
        .map((c) =>
            c.trackType == TrackType.video ? c.copyWith(filterName: filterName) : c)
        .toList();
    _commitProjectChange(
      _activeProject!.copyWith(clips: clips, updatedAt: DateTime.now()),
    );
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
    _commitProjectChange(
      _activeProject!.copyWith(clips: clips, updatedAt: DateTime.now()),
    );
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
    _commitProjectChange(
      _activeProject!.copyWith(clips: clips, updatedAt: DateTime.now()),
    );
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
    _commitProjectChange(
      _activeProject!.copyWith(clips: clips, updatedAt: DateTime.now()),
    );
  }

  void _postChat(String text, {required bool isUser, List<String> actions = const []}) {
    _chatMessages.add(
      ChatMessage(
        id: 'msg_${DateTime.now().microsecondsSinceEpoch}',
        isUser: isUser,
        text: text,
        timestamp: DateTime.now(),
        appliedActions: actions,
      ),
    );
  }

  /// Runs one typed command. Commands that need audio analysis get it first, so
  /// they act on the real file instead of on a flag.
  Future<void> sendAiCommand(String prompt) async {
    final project = _activeProject;
    final trimmed = prompt.trim();
    if (project == null || trimmed.isEmpty) return;

    _postChat(trimmed, isUser: true);
    notifyListeners();

    final lower = trimmed.toLowerCase();
    final needsAudio = ['سكت', 'صمت', 'فراغ', 'silence', 'pause']
        .any((k) => lower.contains(k));
    if (needsAudio && _analysis == null && _media != null) {
      await analyzeSilences(announce: false);
    }

    final result = AiCommandEngine.executeCommand(
      _activeProject!,
      trimmed,
      audioAnalysis: _analysis,
    );
    if (result.appliedActions.isNotEmpty) {
      _commitProjectChange(result.updatedProject);
    }
    _postChat(
      result.replyText,
      isUser: false,
      actions: result.appliedActions,
    );
    notifyListeners();
  }

  void toggleSelectedReversed() {
    final clip = selectedClip;
    if (clip == null) return;
    updateSelectedClip(reversed: !clip.reversed);
  }

  void setExportQuality(ExportQuality quality) {
    if (_activeProject == null) return;
    _commitProjectChange(_activeProject!.copyWith(exportQuality: quality));
  }

  void setTransitionSeconds(double sec) {
    if (_activeProject == null) return;
    _commitProjectChange(
      _activeProject!.copyWith(transitionSec: sec.clamp(0.2, 1.5)),
    );
  }

  // ---- Auto captions -----------------------------------------------------

  bool _isCaptioning = false;
  bool get isCaptioning => _isCaptioning;

  /// Arabic captions from the file's own audio, through Groq's Whisper.
  /// Returns a message for the user either way - it never invents captions.
  Future<String> autoCaptions() async {
    final picked = _media;
    final project = _activeProject;
    if (picked == null || project == null) {
      return 'استورد فيديو الأول علشان أقدر أطلع كابشن من صوته.';
    }
    if (_isCaptioning) return 'لسه بشتغل على الكابشن...';

    final key = await AppSettings.groqKey();
    if (key == null) {
      return 'الكابشن التلقائي محتاج مفتاح Groq مجاني. اضغط "مفتاح الكابشن" '
          'وحطه مرة واحدة.';
    }

    _isCaptioning = true;
    notifyListeners();
    try {
      final audio = await decodeAudioFromMedia(picked);
      final wav = floatSamplesToWav(audio.samples, audio.sampleRate);
      final captions = await CaptionEngine.transcribe(wav: wav, apiKey: key);
      if (captions.isEmpty) return 'مفيش كلام اتسمع في الفيديو ده.';

      final clips = [...project.clips];
      var index = 0;
      for (final c in captions) {
        index++;
        final text = c.text.trim();
        final dur = (c.endSec - c.startSec).clamp(0.6, 12.0);
        clips.add(
          TimelineClip(
            id: 'cap_${DateTime.now().microsecondsSinceEpoch}_$index',
            title: text.length > 16 ? '${text.substring(0, 16)}...' : text,
            trackType: TrackType.caption,
            startSec: c.startSec,
            durationSec: dur,
            captionText: text,
            captionStyle: 'عصري جريء',
          ),
        );
      }
      _commitProjectChange(project.copyWith(clips: clips, updatedAt: DateTime.now()));
      return 'تم: ${captions.length} سطر كابشن من صوت الفيديو. '
          'اضغط على أي سطر في التايم لاين وعدّله من تبويب الكابشن.';
    } on AudioDecodeException catch (e) {
      return e.message;
    } on CaptionException catch (e) {
      return e.message;
    } catch (e) {
      return 'الكابشن فشل: $e';
    } finally {
      _isCaptioning = false;
      notifyListeners();
    }
  }

  // ---- Export ------------------------------------------------------------

  /// Caption clips, in timeline order, ready to be burned in.
  List<ExportCaption> _captionsOf(VideoProject project) {
    final clips = project.clips
        .where((c) =>
            c.trackType == TrackType.caption &&
            (c.captionText ?? c.title).trim().isNotEmpty)
        .toList()
      ..sort((a, b) => a.startSec.compareTo(b.startSec));
    return clips
        .map((c) => ExportCaption(
              startSec: c.startSec,
              endSec: c.endSec,
              text: (c.captionText ?? c.title).trim(),
            ))
        .toList();
  }

  ExportPlan buildExportPlan({int fps = 30, String? fontPath}) {
    final project = _activeProject;
    final picked = _media;
    if (project == null) {
      return ExportPlan(
        segments: const [],
        sourceName: picked?.name ?? 'video',
        fps: fps,
        hasAudio: _hasAudioTrack,
      );
    }
    final clips = _videoClipsOf(project);
    final segments = <ExportSegment>[];
    for (final c in clips) {
      segments.add(
        ExportSegment(
          sourceStartSec: c.sourceStartSec,
          durationSec: c.durationSec,
          speed: c.speed <= 0 ? 1.0 : c.speed,
          reversed: c.reversed,
          filter: c.filterName ?? 'none',
        ),
      );
    }
    final transitionClip = clips.firstWhere(
      (c) => (c.transitionName ?? '').isNotEmpty,
      orElse: () => const TimelineClip(
        id: '_',
        title: '',
        trackType: TrackType.video,
        startSec: 0,
        durationSec: 0,
      ),
    );
    final quality = project.exportQuality;
    return ExportPlan(
      segments: segments,
      sourceName: picked?.filePath ?? picked?.name ?? project.title,
      fps: fps,
      hasAudio: _hasAudioTrack,
      transition: _transitionFilter(transitionClip.transitionName),
      transitionSec: project.transitionSec,
      captions: _captionsOf(project),
      fontPath: fontPath,
      width: quality.width,
      height: quality.height,
      crf: quality.crf,
    );
  }

  /// The app's transition names to ffmpeg's xfade transitions.
  static String _transitionFilter(String? name) {
    switch (name) {
      case 'تلاشي ناعم (Fade)':
        return 'fade';
      case 'زوم سريع (Zoom)':
        return 'zoomin';
      case 'لف الكاميرا (Spin)':
        return 'circleopen';
      case 'سحب خاطف (Whip)':
        return 'slideleft';
      case 'جليتش (Glitch)':
        return 'pixelize';
      default:
        return 'none';
    }
  }

  Future<ExportResult> exportVideo({int fps = 30}) async {
    final picked = _media;
    final fontPath = await ensureCaptionFont();
    final plan = buildExportPlan(fps: fps, fontPath: fontPath);
    if (picked == null) {
      return const ExportResult(
        ok: false,
        message: 'مفيش فيديو مستورد في المشروع ده، فمفيش حاجة تتصدر.',
      );
    }
    if (plan.isEmpty) {
      return const ExportResult(
        ok: false,
        message: 'التايم لاين فاضي — مفيش مقاطع تتصدر.',
      );
    }

    _isExporting = true;
    _exportProgress = 0.0;
    notifyListeners();

    final stem = picked.name.contains('.')
        ? picked.name.substring(0, picked.name.lastIndexOf('.'))
        : picked.name;

    final result = await runExport(
      plan: plan,
      inputPath: picked.filePath ?? picked.name,
      outputName: '$stem-qessa.mp4',
      onProgress: (p) {
        _exportProgress = p;
        notifyListeners();
      },
    );

    _isExporting = false;
    notifyListeners();
    return result;
  }

  @override
  void dispose() {
    _playTimer?.cancel();
    _syncTimer?.cancel();
    _player?.removeListener(_onPlayerChanged);
    _player?.dispose();
    _player = null;
    super.dispose();
  }
}
