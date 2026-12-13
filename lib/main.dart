import 'dart:async';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

const lime = Color(0xffceff66);
const api = MethodChannel('nova');
void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle.light);
  runApp(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: const Color(0xff101113),
        splashFactory: NoSplash.splashFactory,
        colorScheme: ColorScheme.fromSeed(
          seedColor: lime,
          brightness: Brightness.dark,
          primary: lime,
        ),
      ),
      home: const CameraScreen(),
    ),
  );
}

class CameraScreen extends StatefulWidget {
  const CameraScreen({super.key});
  @override
  State<CameraScreen> createState() => Cam();
}

class Cam extends State<CameraScreen> with WidgetsBindingObserver {
  bool front = false,
      recording = false,
      grid = false,
      sound = true,
      busy = false,
      active = true,
      permit = false,
      flash = false,
      auto = true,
      saved = false;
  int mode = 1, seconds = 0, delay = 0, count = 0;
  List? lens;
  double zoom = 0;
  String error = '';
  Timer? timer;
  Offset? focus;
  bool get video => mode == 2;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      run(open);
    });
  }

  @override
  void dispose() {
    timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void notify(String msg) {
    if (mounted)
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          SnackBar(content: Text(msg), duration: const Duration(seconds: 2)),
        );
  }

  Future<void> run(Future<void> Function() work) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await work();
    } catch (e) {
      final msg =
          e is PlatformException
              ? e.message ?? 'Camera unavailable'
              : e.toString();
      notify(msg);
      error = msg;
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<bool> permission(bool mic) async {
    permit = true;
    try {
      return await api.invokeMethod('permit', mic) == true;
    } finally {
      permit = false;
    }
  }

  Future<void> open() async {
    setState(() {
      lens = null;
      zoom = 0;
      flash = false;
      error = '';
      focus = null;
    });
    if (!await permission(false)) {
      error = 'Allow camera access to use NovaCam.';
      return;
    }
    if (!active) return;
    lens = await api.invokeMethod('open', {'front': front, 'video': video});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      active = false;
      timer?.cancel();
      if (recording) saved = true;
      setState(() {
        recording = false;
        lens = null;
        count = 0;
      });
    }
    if (state == AppLifecycleState.resumed) {
      active = true;
      if (!busy && !permit && lens == null) run(open);
    }
  }

  Future<void> shoot() async {
    if (recording) {
      timer?.cancel();
      setState(() => recording = false);
      try {
        await api.invokeMethod('stop');
        saved = true;
        notify('Video saved • DCIM/NovaCam');
      } finally {
        await open();
      }
      return;
    }
    if (lens == null) return;
    if (video && sound && !await permission(true)) {
      notify('Enable microphone access or switch to silent video.');
      return;
    }
    if (lens == null && active) await open();
    for (int i = delay; i > 0; i--) {
      setState(() => count = i);
      await Future.delayed(const Duration(seconds: 1));
      if (!active || count == 0) return;
    }
    count = 0;
    if (video) {
      try {
        await api.invokeMethod('start', sound);
      } catch (e) {
        await open();
        rethrow;
      }
      seconds = 0;
      recording = true;
      timer = Timer.periodic(
        const Duration(seconds: 1),
        (_) => setState(() => seconds++),
      );
      return;
    }
    final data = await api.invokeMethod<Uint8List>('snap');
    if (!mounted || data == null) return;
    await api.invokeMethod('close');
    lens = null;
    final result = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => Editor(data, mode == 0, auto)),
    );
    await api.invokeMethod('discard');
    if (result == true) {
      saved = true;
      notify('Photo saved • DCIM/NovaCam');
    }
    if (active) await open();
  }

  Widget icon(IconData i, String name, VoidCallback f, [bool on = false]) =>
      IconButton(
        tooltip: name,
        onPressed: busy || recording ? null : f,
        icon: Icon(i, color: on ? lime : Colors.white),
      );
  Widget preview() {
    if (lens == null)
      return busy
          ? const CircularProgressIndicator()
          : Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(error, textAlign: TextAlign.center),
              TextButton(
                onPressed: () => run(open),
                child: const Text('Retry'),
              ),
              TextButton(
                onPressed: () => api.invokeMethod('settings'),
                child: const Text('App settings'),
              ),
            ],
          );
    return AspectRatio(
      aspectRatio: lens![1],
      child: LayoutBuilder(
        builder:
            (context, box) => GestureDetector(
              onTapDown: (d) {
                if (recording || busy) return;
                final pt = d.localPosition;
                setState(() => focus = pt);
                run(() async {
                  await api.invokeMethod('focus', {
                    'x': pt.dx / box.maxWidth,
                    'y': pt.dy / box.maxHeight,
                  });
                });
                Future.delayed(const Duration(seconds: 2), () {
                  if (mounted && focus == pt) setState(() => focus = null);
                });
              },
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Texture(textureId: lens![0]),
                  if (grid)
                    for (final v in [1 / 3, 2 / 3]) ...[
                      Positioned(
                        left: box.maxWidth * v,
                        width: 1,
                        top: 0,
                        bottom: 0,
                        child: const ColoredBox(color: Colors.white38),
                      ),
                      Positioned(
                        top: box.maxHeight * v,
                        height: 1,
                        left: 0,
                        right: 0,
                        child: const ColoredBox(color: Colors.white38),
                      ),
                    ],
                  if (focus != null)
                    Positioned(
                      left: focus!.dx - 28,
                      top: focus!.dy - 28,
                      child: Container(
                        width: 56,
                        height: 56,
                        decoration: BoxDecoration(
                          border: Border.all(color: lime, width: 2),
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  if (count > 0)
                    Center(
                      child: Text(
                        '$count',
                        style: const TextStyle(fontSize: 80, color: lime),
                      ),
                    ),
                  if (recording)
                    Align(
                      alignment: Alignment.topCenter,
                      child: Container(
                        margin: const EdgeInsets.all(12),
                        padding: const EdgeInsets.all(8),
                        color: Colors.red,
                        child: Text(
                          '● REC   ${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, "0")}',
                        ),
                      ),
                    ),
                ],
              ),
            ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              children: [
                const Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'NovaCam',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 21,
                        letterSpacing: -1,
                      ),
                    ),
                  ),
                ),
                icon(
                  flash ? Icons.flash_on : Icons.flash_off,
                  'Flash',
                  () => run(() async {
                    await api.invokeMethod(
                      'flash',
                      flash
                          ? 'off'
                          : video
                          ? 'torch'
                          : 'on',
                    );
                    flash = !flash;
                  }),
                  flash,
                ),
                icon(
                  Icons.grid_3x3,
                  'Grid',
                  () => setState(() => grid = !grid),
                  grid,
                ),
                icon(
                  delay == 0
                      ? Icons.timer_off
                      : delay == 3
                      ? Icons.timer_3
                      : Icons.timer_10,
                  'Timer',
                  () => setState(
                    () =>
                        delay =
                            delay == 0
                                ? 3
                                : delay == 3
                                ? 10
                                : 0,
                  ),
                  delay > 0,
                ),
                if (video)
                  icon(
                    sound ? Icons.mic : Icons.mic_off,
                    'Record audio',
                    () => setState(() => sound = !sound),
                    sound,
                  )
                else
                  icon(
                    Icons.auto_awesome,
                    'Auto enhance',
                    () => setState(() => auto = !auto),
                    auto,
                  ),
              ],
            ),
          ),
          Expanded(
            child: Container(
              color: Colors.black,
              width: double.infinity,
              child: Center(child: preview()),
            ),
          ),
          if (lens != null)
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  video
                      ? {6: 'FHD', 5: 'HD', 4: '480p'}[lens![5]] ?? 'AUTO'
                      : '${(lens![2] * lens![3] / 1e6).toStringAsFixed(1)} MP',
                  style: const TextStyle(fontSize: 12, color: lime),
                ),
                if (lens![4] > 0)
                  SizedBox(
                    width: 165,
                    child: Slider(
                      value: zoom,
                      max: lens![4].toDouble(),
                      onChanged:
                          recording || busy
                              ? null
                              : (v) {
                                setState(() => zoom = v);
                                api.invokeMethod('zoom', v.round()).catchError((
                                  _,
                                ) {
                                  return null;
                                });
                              },
                    ),
                  ),
                const Text('AWB', style: TextStyle(fontSize: 12)),
              ],
            ),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (int i = 0; i < 3; i++)
                TextButton(
                  onPressed:
                      busy || recording
                          ? null
                          : () => run(() async {
                            mode = i;
                            await open();
                          }),
                  child: Text(
                    ['PORTRAIT', 'PHOTO', 'VIDEO'][i],
                    style: TextStyle(
                      fontSize: 12,
                      letterSpacing: 1,
                      color: i == mode ? lime : Colors.white54,
                    ),
                  ),
                ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(bottom: 14, top: 6),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                icon(
                  Icons.photo_library_outlined,
                  'Last capture',
                  () => run(() async {
                    await api.invokeMethod('view');
                  }),
                  saved,
                ),
                Semantics(
                  label: recording ? 'Stop recording' : 'Capture',
                  button: true,
                  child: GestureDetector(
                    onTap: () => run(shoot),
                    child: Container(
                      width: 76,
                      height: 76,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(width: 3, color: Colors.white),
                      ),
                      child:
                          busy
                              ? const CircularProgressIndicator()
                              : AnimatedContainer(
                                duration: const Duration(milliseconds: 200),
                                width: recording ? 30 : 60,
                                height: recording ? 30 : 60,
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(
                                    recording ? 6 : 40,
                                  ),
                                  color:
                                      video ? Colors.redAccent : Colors.white,
                                ),
                              ),
                    ),
                  ),
                ),
                icon(
                  Icons.cameraswitch_outlined,
                  'Switch lens',
                  () => run(() async {
                    front = !front;
                    await open();
                  }),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

class Editor extends StatefulWidget {
  final Uint8List data;
  final bool blur, auto;
  const Editor(this.data, this.blur, this.auto, {super.key});
  @override
  State<Editor> createState() => EditState();
}

class EditState extends State<Editor> {
  late bool blur = widget.blur, auto = widget.auto;
  double x = .5, y = .5, r = .35;
  bool saving = false;
  double? ratio;
  @override
  void initState() {
    super.initState();
    decodeImageFromList(widget.data).then((image) {
      if (mounted) setState(() => ratio = image.width / image.height);
      image.dispose();
    });
  }

  Future<void> save() async {
    setState(() => saving = true);
    try {
      await api.invokeMethod('save', {
        'auto': auto,
        'blur': blur,
        'size': r,
        'x': x,
        'y': y,
      });
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() => saving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Save failed. Check storage and retry.'),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !saving,
    child: Scaffold(
      appBar: AppBar(
        title: const Text('Review'),
        actions: [
          FilledButton(
            onPressed: saving ? null : save,
            child: Text(saving ? 'Saving…' : 'Save'),
          ),
          const SizedBox(width: 12),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: Center(
                child:
                    ratio == null
                        ? const CircularProgressIndicator()
                        : AspectRatio(
                          aspectRatio: ratio!,
                          child: LayoutBuilder(
                            builder: (ctx, b) {
                              void point(Offset p) => setState(() {
                                x = (p.dx / b.maxWidth).clamp(0, 1);
                                y = (p.dy / b.maxHeight).clamp(0, 1);
                                blur = true;
                              });
                              final radius = b.maxWidth * r;
                              return GestureDetector(
                                onTapDown: (d) => point(d.localPosition),
                                onPanUpdate: (d) => point(d.localPosition),
                                child: Stack(
                                  fit: StackFit.expand,
                                  children: [
                                    Image.memory(widget.data, fit: BoxFit.fill),
                                    if (blur)
                                      Positioned(
                                        left: x * b.maxWidth - radius,
                                        top: y * b.maxHeight - radius,
                                        child: Container(
                                          width: radius * 2,
                                          height: radius * 2,
                                          decoration: BoxDecoration(
                                            shape: BoxShape.circle,
                                            border: Border.all(
                                              color: lime,
                                              width: 2,
                                            ),
                                          ),
                                          child: const Center(
                                            child: Icon(Icons.add, color: lime),
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              );
                            },
                          ),
                        ),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              blur
                  ? 'Drag the circle over your subject'
                  : 'Tap a subject to set the focus area',
            ),
            if (blur)
              Slider(
                value: r,
                min: .09,
                max: .8,
                onChanged: (v) => setState(() => r = v),
              ),
            Wrap(
              spacing: 12,
              children: [
                FilterChip(
                  label: const Text('Auto color'),
                  selected: auto,
                  onSelected: (v) => setState(() => auto = v),
                ),
                FilterChip(
                  label: const Text('Lens blur'),
                  selected: blur,
                  onSelected: (v) => setState(() => blur = v),
                ),
              ],
            ),
            const Padding(
              padding: EdgeInsets.all(12),
              child: Text(
                'Effects are applied when you save.',
                style: TextStyle(color: Colors.white60),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
