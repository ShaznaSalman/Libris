import 'package:flutter/material.dart';

class Avatar {
  const Avatar(this.id, this.emoji, this.label, this.top, this.bottom);
  final String id;
  final String emoji;
  final String label;
  final Color top;
  final Color bottom;
}

const avatars = [
  Avatar('owl', '🦉', 'Owl', Color(0xFFFFE0A3), Color(0xFFC98A3D)),
  Avatar('fox', '🦊', 'Fox', Color(0xFFBFE8D4), Color(0xFF4FA58A)),
  Avatar('cat', '🐱', 'Cat', Color(0xFFD9CCFF), Color(0xFF8468D6)),
  Avatar('panda', '🐼', 'Panda', Color(0xFFC9F2B8), Color(0xFF62AE5A)),
  Avatar('rabbit', '🐰', 'Rabbit', Color(0xFFFFD3E2), Color(0xFFE0719A)),
  Avatar('bear', '🐻', 'Bear', Color(0xFFCDE9FF), Color(0xFF5B9BD5)),
  Avatar('koala', '🐨', 'Koala', Color(0xFFD7F5C9), Color(0xFF7DB56B)),
  Avatar('tiger', '🐯', 'Tiger', Color(0xFFBDEBEF), Color(0xFF3E9BA8)),
  Avatar('lion', '🦁', 'Lion', Color(0xFFC7DBFF), Color(0xFF5577C9)),
  Avatar('frog', '🐸', 'Frog', Color(0xFFFFF0A8), Color(0xFFE0B13C)),
  Avatar('penguin', '🐧', 'Penguin', Color(0xFFD5F3FF), Color(0xFF64B3D9)),
  Avatar('unicorn', '🦄', 'Unicorn', Color(0xFFE2D4FF), Color(0xFF7C6BE0)),
  Avatar('dragon', '🐲', 'Dragon', Color(0xFFFFCFC2), Color(0xFFD9634A)),
  Avatar('octopus', '🐙', 'Octopus', Color(0xFFB5E6F5), Color(0xFF2F7FB0)),
  Avatar('whale', '🐳', 'Whale', Color(0xFFFFE3CF), Color(0xFFF0A072)),
  Avatar('turtle', '🐢', 'Turtle', Color(0xFFC4ECFF), Color(0xFF4A9CC7)),
  Avatar('hedgehog', '🦔', 'Hedgehog', Color(0xFFE5F2B5), Color(0xFF9CB545)),
  Avatar('butterfly', '🦋', 'Butterfly', Color(0xFFFFDDEB), Color(0xFFE58AB0)),
  Avatar('bee', '🐝', 'Bee', Color(0xFFCFEFFF), Color(0xFF6FB7E0)),
  Avatar('moon', '🌙', 'Moon', Color(0xFF7A78C9), Color(0xFF2B2A63)),
  Avatar('blossom', '🌸', 'Blossom', Color(0xFFD4F1E4), Color(0xFF6DB79A)),
  Avatar('cactus', '🌵', 'Cactus', Color(0xFFFFE2B8), Color(0xFFE39A5B)),
  Avatar('rocket', '🚀', 'Rocket', Color(0xFF8E9BE8), Color(0xFF35408F)),
  Avatar('books', '📚', 'Books', Color(0xFFFFE9C7), Color(0xFFD5A35B)),
];

Avatar avatarById(String id) =>
    avatars.firstWhere((a) => a.id == id, orElse: () => avatars.first);

class AvatarCircle extends StatelessWidget {
  const AvatarCircle(this.id, {super.key, this.size = 48});
  final String id;
  final double size;

  @override
  Widget build(BuildContext context) {
    final a = avatarById(id);
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [a.top, a.bottom],
        ),
      ),
      child: ExcludeSemantics(
        child: Text(
          a.emoji,
          textScaler: TextScaler.noScaling,
          style: TextStyle(fontSize: size * 0.56, height: 1.15),
        ),
      ),
    );
  }
}

class AvatarPicker extends StatelessWidget {
  const AvatarPicker({super.key, required this.selected, required this.onPick});
  final String selected;
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final a in avatars)
          Semantics(
            button: true,
            selected: a.id == selected,
            label: '${a.label} avatar',
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: () => onPick(a.id),
              child: Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    width: 3,
                    color: a.id == selected
                        ? scheme.primary
                        : Colors.transparent,
                  ),
                ),
                child: AvatarCircle(a.id, size: 46),
              ),
            ),
          ),
      ],
    );
  }
}
