import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

void main() => runApp(const AIPhotoUltraApp());

const _bg = Color(0xFF090B12);
const _panel = Color(0xFF151925);
const _purple = Color(0xFF9B7BFF);
const _cyan = Color(0xFF54D8E8);

// Runs in a background isolate so the screen does not freeze.
Uint8List _processImage(Map<String, Object> args) {
  var decoded = img.decodeImage(args['bytes'] as Uint8List);
  if (decoded == null) throw Exception('Unsupported or damaged image.');
  decoded = img.bakeOrientation(decoded);

  final multiplier = args['multiplier'] as int;
  final longSide = math.max(decoded.width, decoded.height);
  // Same scale for both sides, so the photo is not stretched.
  final scale = math.min(multiplier.toDouble(), 4096 / longSide);
  final resized = img.copyResize(
    decoded,
    width: (decoded.width * scale).round(),
    height: (decoded.height * scale).round(),
    interpolation: img.Interpolation.cubic,
  );
  return img.encodeJpg(_sharpen(resized, args['amount'] as double), quality: 96);
}

img.Image _sharpen(img.Image input, double amount) {
  if (amount <= 0.01 || input.width < 3 || input.height < 3) return input;
  final output = img.Image.from(input);
  for (var y = 1; y < input.height - 1; y++) {
    for (var x = 1; x < input.width - 1; x++) {
      final c = input.getPixel(x, y);
      final l = input.getPixel(x - 1, y);
      final r = input.getPixel(x + 1, y);
      final t = input.getPixel(x, y - 1);
      final b = input.getPixel(x, y + 1);
      int sharp(num center, num sides) =>
          (center + (4 * center - sides) * amount).round().clamp(0, 255);
      output.setPixelRgb(
        x,
        y,
        sharp(c.r, l.r + r.r + t.r + b.r),
        sharp(c.g, l.g + r.g + t.g + b.g),
        sharp(c.b, l.b + r.b + t.b + b.b),
      );
    }
  }
  return output;
}

class AIPhotoUltraApp extends StatelessWidget {
  const AIPhotoUltraApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'AI Photo Ultra',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: _bg,
        colorScheme: const ColorScheme.dark(
          primary: _purple,
          secondary: _cyan,
          surface: _panel,
        ),
        useMaterial3: true,
      ),
      home: const HomeScreen(),
    );
  }
}

enum EnhanceMode { natural, detail, portrait }
enum UpscaleFactor { x2, x4, x8 }

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _picker = ImagePicker();
  File? _original;
  File? _enhanced;
  bool _working = false;
  double _strength = 0.55;
  EnhanceMode _mode = EnhanceMode.natural;
  UpscaleFactor _factor = UpscaleFactor.x2;
  String? _status;

  Future<void> _pickImage() async {
    if (_working) return;
    try {
      final picked = await _picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 100,
        maxWidth: 6000,
      );
      if (picked == null || !mounted) return;
      setState(() {
        _original = File(picked.path);
        _enhanced = null;
        _status = 'Photo ready. Choose an enhancement option.';
      });
    } catch (e) {
      if (mounted) setState(() => _status = 'Could not open image: $e');
    }
  }

  Future<void> _enhanceOffline() async {
    final source = _original;
    if (source == null || _working) return;
    setState(() {
      _working = true;
      _enhanced = null;
      _status = 'Enhancing… please keep the app open (1-2 minutes).';
    });
    try {
      final result = await compute(_processImage, <String, Object>{
        'bytes': await source.readAsBytes(),
        'multiplier': switch (_factor) {
          UpscaleFactor.x2 => 2,
          UpscaleFactor.x4 => 4,
          UpscaleFactor.x8 => 8,
        },
        'amount': (_strength * 1.25).clamp(0.0, 1.25),
      });
      final directory = await getApplicationDocumentsDirectory();
      final output = File(
        '${directory.path}/ai_photo_ultra_${DateTime.now().millisecondsSinceEpoch}.jpg',
      );
      await output.writeAsBytes(result);
      if (!mounted) return;
      setState(() {
        _enhanced = output;
        _status = 'Done! Scroll down to see the result.';
      });
    } catch (e) {
      if (mounted) setState(() => _status = 'Enhancement failed: $e');
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _shareResult() async {
    final file = _enhanced;
    if (file == null) return;
    await Share.shareXFiles([XFile(file.path)], text: 'Enhanced with AI Photo Ultra');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: _bg,
        title: const Row(children: [
          Icon(Icons.auto_awesome, color: _purple),
          SizedBox(width: 9),
          Text('AI Photo Ultra', style: TextStyle(fontWeight: FontWeight.w800)),
        ]),
        actions: [
          IconButton(
            tooltip: 'About',
            onPressed: () => showAboutDialog(
              context: context,
              applicationName: 'AI Photo Ultra',
              applicationVersion: '1.0.1 Phase 1',
            ),
            icon: const Icon(Icons.info_outline),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(18, 8, 18, 28),
          children: [
            _hero(),
            const SizedBox(height: 20),
            _photoArea(),
            const SizedBox(height: 20),
            _settingsPanel(),
            const SizedBox(height: 18),
            _enhanceButton(),
            if (_status != null) ...[
              const SizedBox(height: 12),
              Text(_status!, style: const TextStyle(color: Colors.white70)),
            ],
            if (_enhanced != null) ...[
              const SizedBox(height: 20),
              Image.file(_enhanced!, fit: BoxFit.contain),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: _shareResult,
                icon: const Icon(Icons.ios_share),
                label: const Text('Save / Share enhanced photo'),
              ),
            ],
            const SizedBox(height: 20),
            const Card(
              child: ListTile(
                leading: Icon(Icons.cloud_outlined, color: _cyan),
                title: Text('Cloud AI restoration'),
                subtitle: Text('Real-ESRGAN and face restoration: coming in Phase 2.'),
              ),
            ),
            const SizedBox(height: 14),
            const Text(
              'Offline mode resizes and sharpens pixels. It does not use generative AI. Output is limited to 4096px on the long side.',
              style: TextStyle(color: Colors.white38, fontSize: 11),
            ),
          ],
        ),
      ),
    );
  }

  Widget _hero() => Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          gradient: const LinearGradient(
            colors: [Color(0xFF29204D), Color(0xFF142A3C), _panel],
          ),
        ),
        child: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Bring every detail\nback to life.',
                style: TextStyle(fontSize: 29, height: 1.12, fontWeight: FontWeight.w800)),
            SizedBox(height: 8),
            Text('Upscale, sharpen and improve your photos.',
                style: TextStyle(color: Colors.white70)),
          ],
        ),
      );

  Widget _photoArea() => Container(
        height: 220,
        decoration: BoxDecoration(color: _panel, borderRadius: BorderRadius.circular(20)),
        child: InkWell(
          onTap: _pickImage,
          child: _original == null
              ? const Center(child: Text('Tap to select a photo'))
              : Image.file(_original!, fit: BoxFit.contain),
        ),
      );

  Widget _settingsPanel() => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Upscale factor'),
          Wrap(
            spacing: 8,
            children: UpscaleFactor.values
                .map((f) => ChoiceChip(
                      label: Text(switch (f) {
                        UpscaleFactor.x2 => '2×',
                        UpscaleFactor.x4 => '4×',
                        UpscaleFactor.x8 => '8×',
                      }),
                      selected: _factor == f,
                      onSelected: (_) => setState(() => _factor = f),
                    ))
                .toList(),
          ),
          const SizedBox(height: 12),
          const Text('Enhancement style'),
          Wrap(
            spacing: 8,
            children: EnhanceMode.values
                .map((m) => ChoiceChip(
                      label: Text(switch (m) {
                        EnhanceMode.natural => 'Natural',
                        EnhanceMode.detail => 'More detail',
                        EnhanceMode.portrait => 'Portrait',
                      }),
                      selected: _mode == m,
                      onSelected: (_) => setState(() {
                        _mode = m;
                        _strength = switch (m) {
                          EnhanceMode.natural => 0.4,
                          EnhanceMode.detail => 0.7,
                          EnhanceMode.portrait => 0.25,
                        };
                      }),
                    ))
                .toList(),
          ),
          const SizedBox(height: 12),
          Text('Strength ${(_strength * 100).round()}%', style: const TextStyle(color: _cyan)),
          Slider(value: _strength, onChanged: (v) => setState(() => _strength = v)),
        ],
      );

  Widget _enhanceButton() => SizedBox(
        height: 54,
        child: FilledButton.icon(
          onPressed: _original == null || _working ? null : _enhanceOffline,
          icon: _working
              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.auto_awesome),
          label: Text(_working ? 'Enhancing…' : 'Enhance photo offline'),
        ),
      );
}
