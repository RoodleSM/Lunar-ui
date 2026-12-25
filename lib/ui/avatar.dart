import 'dart:convert';
import 'package:flutter/material.dart';
import '../state.dart';
import '../theme.dart';

const kAvatarColors = [kAccent, Color(0xff7c5cff), Color(0xffe0457b), Color(0xffff8a3d), Color(0xff1faa6b), Color(0xff4a4f66)];
const kStatusNames = ['Online', 'Ausente', 'Ocupado', 'Invisível'];
const kStatusColors = [kOnline, Color(0xffffc43d), Color(0xffff453a), Color(0xff8e8e93)];

/// Foto do perfil (ou a inicial sobre a cor escolhida), com a bolinha de status.
class LunarAvatar extends StatelessWidget {
  final AppState state;
  final double size;
  const LunarAvatar({super.key, required this.state, this.size = 44});

  @override
  Widget build(BuildContext context) {
    final name = state.displayName;
    final photo = state.photoBytes;
    final dot = size * 0.26;
    return SizedBox(
      width: size,
      height: size,
      child: Stack(children: [
        CircleAvatar(
          radius: size / 2,
          backgroundColor: kAvatarColors[state.avatarColor],
          backgroundImage: photo == null ? null : MemoryImage(photo),
          child: photo != null
              ? null
              : Text(name.characters.first.toUpperCase(),
                  style: TextStyle(color: kInk, fontSize: size * 0.45, fontWeight: FontWeight.w700)),
        ),
        Positioned(
          right: 0,
          bottom: 0,
          child: Container(
            width: dot,
            height: dot,
            decoration: BoxDecoration(
              color: kStatusColors[state.status],
              shape: BoxShape.circle,
              border: Border.all(color: kBg, width: dot * 0.16),
            ),
          ),
        ),
      ]),
    );
  }
}
