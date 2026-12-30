import 'dart:io';
import 'dart:math' as math;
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
        fontFamily: 'Roboto',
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

  Future<void> _pickImage(ImageSource source) async {
    try {
      final picked = await _picker.pickImage(
        source: source,
        imageQuality: 100,
        maxWidth: 6000,
      );
      if (picked == null) return;
      setState(() {
        _original = File(picked.path);
        _enhanced = null;
        _status = 'Photo ready. Choose an enhancement option.';
      });
    } catch (e) {
      _message('Could not open image: $e');
    }
  }

  Future<void> _enhanceOffline() async {
    final source = _original;
    if (source == null || _working) return;
    setState(() {
      _working = true;
      _status = 'Enhancing on this device…';
    });
    try {
      final bytes = await source.readAsBytes();
      final decoded = img.decodeImage(bytes);
      if (decoded == null) throw Exception('Unsupported or damaged image.');

      // Phase 1 offline engine: resize + modest unsharp-mask-like convolution.
      // This improves presentation but cannot recover details absent from the source.
      final multiplier = switch (_factor) {
        UpscaleFactor.x2 => 2,
        UpscaleFactor.x4 => 4,
        UpscaleFactor.x8 => 8,
      };
      final maxSide = 4096;
      final targetW = math.min(decoded.width * multiplier, maxSide);
      final targetH = math.min(decoded.height * multiplier, maxSide);
      final resized = img.copyResize(
        decoded,
        width: targetW,
        height: targetH,
        interpolation: img.Interpolation.cubic,
      );

      final amount = (_strength * 1.25).clamp(0.0, 1.25);
      final sharpened = _sharpen(resized, amount);
      final directory = await getApplicationDocumentsDirectory();
      final output = File(
        '${directory.path}/ai_photo_ultra_${DateTime.now().millisecondsSinceEpoch}.jpg',
      );
      await output.writeAsBytes(img.encodeJpg(sharpened, quality: 96));
      if (!mounted) return;
      setState(() {
        _enhanced = output;
        _status = 'Offline enhancement complete. Saved in app storage.';
      });
    } catch (e) {
      if (mounted) setState(() => _status = 'Enhancement failed: $e');
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  img.Image _sharpen(img.Image input, double amount) {
    if (amount <= 0.01 || input.width < 3 || input.height < 3) return input;
    final output = img.Image(width: input.width, height: input.height);
    const kernel = [0, -1, 0, -1, 5, -1, 0, -1, 0];
    for (var y = 0; y < input.height; y++) {
      for (var x = 0; x < input.width; x++) {
        final center = input.getPixel(x, y);
        if (x == 0 || y == 0 || x == input.width - 1 || y == input.height - 1) {
          output.setPixel(x, y, center);
          continue;
        }
        final sums = [0.0, 0.0, 0.0];
        var k = 0;
        for (var dy = -1; dy <= 1; dy++) {
          for (var dx = -1; dx <= 1; dx++) {
            final p = input.getPixel(x + dx, y + dy);
            final weight = kernel[k++].toDouble();
            sums[0] += p.r * weight;
            sums[1] += p.g * weight;
            sums[2] += p.b * weight;
          }
        }
        final channels = [
          center.r + (sums[0] - center.r) * amount,
          center.g + (sums[1] - center.g) * amount,
          center.b + (sums[2] - center.b) * amount,
        ];
        output.setPixelRgb(
          x, y,
          channels[0].round().clamp(0, 255),
          channels[1].round().clamp(0, 255),
          channels[2].round().clamp(0, 255),
        );
      }
    }
    return output;
  }

  Future<void> _shareResult() async {
    final file = _enhanced;
    if (file == null) return;
    await Share.shareXFiles([XFile(file.path)], text: 'Enhanced with AI Photo Ultra');
  }

  void _message(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: _bg,
        titleSpacing: 20,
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
              applicationVersion: '1.0.0 Phase 1',
              children: const [
                Text('Offline enhancement is available in this prototype. Cloud AI restoration will be connected in a later phase.'),
              ],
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
            _sectionTitle('Your photo', 'Choose an image to begin'),
            const SizedBox(height: 10),
            _photoArea(),
            const SizedBox(height: 20),
            _sectionTitle('Enhancement settings', 'Tune your output'),
            const SizedBox(height: 12),
            _settingsPanel(),
            const SizedBox(height: 18),
            _enhanceButton(),
            if (_status != null) ...[
              const SizedBox(height: 12),
              Text(_status!, style: const TextStyle(color: Colors.white70, fontSize: 12)),
            ],
            if (_enhanced != null) ...[
              const SizedBox(height: 20),
              _sectionTitle('Enhanced result', 'Your processed image'),
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(18),
                child: Image.file(_enhanced!, fit: BoxFit.contain),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: _shareResult,
                icon: const Icon(Icons.ios_share),
                label: const Text('Save / Share enhanced photo'),
              ),
            ],
            const SizedBox(height: 20),
            _cloudCard(),
            const SizedBox(height: 14),
            const Text(
              'Note: Offline mode resizes and sharpens pixels. It does not use generative AI and cannot reliably recreate missing facial or image details. Cloud AI restoration is planned for Phase 2.',
              style: TextStyle(color: Colors.white38, fontSize: 11, height: 1.5),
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
        colors: [Color(0xFF29204D), Color(0xFF142A3C), Color(0xFF151925)],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      ),
      border: Border.all(color: Colors.white.withValues(alpha: .08)),
    ),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(color: Colors.white.withValues(alpha: .10), borderRadius: BorderRadius.circular(30)),
        child: const Text('AI-POWERED PHOTO STUDIO', style: TextStyle(fontSize: 10, letterSpacing: 1.2, fontWeight: FontWeight.bold)),
      ),
      const SizedBox(height: 15),
      const Text('Bring every detail\nback to life.', style: TextStyle(fontSize: 29, height: 1.12, fontWeight: FontWeight.w800)),
      const SizedBox(height: 8),
      const Text('Upscale, sharpen and improve your photos.', style: TextStyle(color: Colors.white70)),
      const SizedBox(height: 16),
      Row(children: const [
        _MiniFeature(icon: Icons.hd, label: 'HD output'),
        SizedBox(width: 14),
        _MiniFeature(icon: Icons.offline_bolt, label: 'Offline tools'),
      ]),
    ]),
  );

  Widget _sectionTitle(String title, String subtitle) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
      const SizedBox(height: 3),
      Text(subtitle, style: const TextStyle(color: Colors.white54, fontSize: 12)),
    ],
  );

  Widget _photoArea() => Container(
    height: 220,
    decoration: BoxDecoration(
      color: _panel,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: _purple.withValues(alpha: .35)),
    ),
    child: _original == null
      ? InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: () => _pickImage(ImageSource.gallery),
          child: const Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(Icons.add_photo_alternate_outlined, size: 42, color: _purple),
            SizedBox(height: 10),
            Text('Select a photo', style: TextStyle(fontWeight: FontWeight.bold)),
            SizedBox(height: 4),
            Text('JPG, PNG or image from gallery', style: TextStyle(color: Colors.white54, fontSize: 12)),
          ]),
        )
      : Stack(fit: StackFit.expand, children: [
          ClipRRect(borderRadius: BorderRadius.circular(20), child: Image.file(_original!, fit: BoxFit.contain)),
          Positioned(
            right: 10, top: 10,
            child: IconButton.filled(
              onPressed: () => _pickImage(ImageSource.gallery),
              icon: const Icon(Icons.edit),
              tooltip: 'Change photo',
            ),
          ),
        ]),
  );

  Widget _settingsPanel() => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(color: _panel, borderRadius: BorderRadius.circular(20), border: Border.all(color: Colors.white10)),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Text('Upscale factor', style: TextStyle(fontWeight: FontWeight.bold)),
      const SizedBox(height: 10),
      Row(children: UpscaleFactor.values.map((factor) {
        final selected = _factor == factor;
        final label = switch (factor) { UpscaleFactor.x2 => '2×', UpscaleFactor.x4 => '4×', UpscaleFactor.x8 => '8×' };
        return Expanded(child: Padding(
          padding: const EdgeInsets.only(right: 7),
          child: ChoiceChip(
            label: Center(child: Text(label)),
            selected: selected,
            onSelected: (_) => setState(() => _factor = factor),
            selectedColor: _purple.withValues(alpha: .25),
            side: BorderSide(color: selected ? _purple : Colors.white12),
          ),
        ));
      }).toList()),
      const SizedBox(height: 12),
      const Text('Enhancement style', style: TextStyle(fontWeight: FontWeight.bold)),
      const SizedBox(height: 9),
      Wrap(spacing: 7, runSpacing: 7, children: [
        _modeChip(EnhanceMode.natural, 'Natural'),
        _modeChip(EnhanceMode.detail, 'More detail'),
        _modeChip(EnhanceMode.portrait, 'Portrait'),
      ]),
      const SizedBox(height: 16),
      Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        const Text('Enhancement strength', style: TextStyle(fontWeight: FontWeight.bold)),
        Text('${(_strength * 100).round()}%', style: const TextStyle(color: _cyan, fontWeight: FontWeight.bold)),
      ]),
      Slider(
        value: _strength,
        onChanged: (v) => setState(() => _strength = v),
        min: 0, max: 1,
      ),
      const Text('Higher strength applies stronger sharpening.', style: TextStyle(color: Colors.white38, fontSize: 11)),
    ]),
  );

  Widget _modeChip(EnhanceMode mode, String label) => ChoiceChip(
    label: Text(label),
    selected: _mode == mode,
    onSelected: (_) => setState(() => _mode = mode),
    selectedColor: _cyan.withValues(alpha: .18),
    side: BorderSide(color: _mode == mode ? _cyan : Colors.white12),
  );

  Widget _enhanceButton() => SizedBox(
    height: 54,
    child: FilledButton.icon(
      onPressed: _original == null || _working ? null : _enhanceOffline,
      icon: _working
        ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
        : const Icon(Icons.auto_awesome),
      label: Text(_working ? 'Enhancing…' : 'Enhance photo offline'),
      style: FilledButton.styleFrom(
        backgroundColor: _purple,
        foregroundColor: Colors.white,
        textStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
    ),
  );

  Widget _cloudCard() => Container(
    padding: const EdgeInsets.all(15),
    decoration: BoxDecoration(
      color: const Color(0xFF101E2A),
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: _cyan.withValues(alpha: .25)),
    ),
    child: const Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Icon(Icons.cloud_outlined, color: _cyan, size: 25),
      SizedBox(width: 12),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Cloud AI restoration', style: TextStyle(fontWeight: FontWeight.bold)),
        SizedBox(height: 4),
        Text('Real-ESRGAN and face restoration will be connected in Phase 2. Internet connection will be required.', style: TextStyle(color: Colors.white60, fontSize: 11, height: 1.4)),
        SizedBox(height: 7),
        Text('COMING IN PHASE 2', style: TextStyle(color: _cyan, fontSize: 9, letterSpacing: 1.1, fontWeight: FontWeight.bold)),
      ])),
    ]),
  );
}

class _MiniFeature extends StatelessWidget {
  final IconData icon;
  final String label;
  const _MiniFeature({required this.icon, required this.label});
  @override
  Widget build(BuildContext context) => Row(children: [
    Icon(icon, color: _cyan, size: 17),
    const SizedBox(width: 5),
    Text(label, style: const TextStyle(fontSize: 11, color: Colors.white70)),
  ]);
}
