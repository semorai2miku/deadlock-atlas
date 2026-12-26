import 'package:luma/luma_ui.dart';
import 'package:luma/src/appearance/appearance.dart';
import 'package:luma/src/gallery/controls_page.dart';
import 'package:luma/src/gallery/identity.dart';
import 'package:luma/src/gallery/samples.dart';
import 'package:luma/src/gallery/status_sample.dart';
import 'package:material_ui/material_ui.dart';

class Overview extends StatelessWidget {
  const Overview({required this.value, required this.onChange, super.key});

  final Appearance value;
  final ValueChanged<Appearance> onChange;

  @override
  Widget build(BuildContext context) {
    final gap = SizedBox(height: context.luma.gap);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PaletteBanner(appearance: value, onChange: onChange),
        gap,
        LumaColumns(
          first: Column(
            children: [
              const ActionSamples(),
              gap,
              AppearanceControls(value: value, onChange: onChange),
            ],
          ),
          second: Column(
            children: [const SliderSample(), gap, const FeedbackSamples()],
          ),
        ),
      ],
    );
  }
}

class FeedbackPage extends StatelessWidget {
  const FeedbackPage({super.key});

  @override
  Widget build(BuildContext context) => LumaColumns(
    first: Column(
      children: [
        const FeedbackSamples(),
        SizedBox(height: context.luma.gap),
        const SliderSample(showProgress: true),
      ],
    ),
    second: const StatusSample(),
  );
}
