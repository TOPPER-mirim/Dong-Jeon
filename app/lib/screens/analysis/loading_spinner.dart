import 'package:flutter/widgets.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// 계속 도는 동그라미
class LoadingSpinner extends StatefulWidget {
  const LoadingSpinner(this.asset, {super.key});

  final String asset;

  @override
  State<LoadingSpinner> createState() => _LoadingSpinnerState();
}

class _LoadingSpinnerState extends State<LoadingSpinner>
    with SingleTickerProviderStateMixin {
  late final AnimationController _turns = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 1),
  )..repeat();

  @override
  void dispose() {
    _turns.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RotationTransition(
      turns: _turns,
      child: SvgPicture.asset(widget.asset),
    );
  }
}
