import 'package:flutter/material.dart';

import '../theme/app_palette.dart';

/// Logo de Mascoti (perro y gato con corazón): `assets/logo/`.
/// - [BrandLogo.full]: logo completo con "MASCOTI · Tu Veterinario Digital"
///   (bienvenida).
/// - [BrandLogo.mark]: solo el símbolo, en un cuadro (encabezado angosto).
/// - [BrandLogo.wordmark]: símbolo y "Mascoti" (encabezado).
///
/// El logo está hecho para fondo blanco: va siempre sobre blanco, también en
/// modo oscuro y alto contraste (igual que la placa QR).
class BrandLogo extends StatelessWidget {
  const BrandLogo.mark({super.key, this.size = 96}) : _kind = _Kind.mark;

  const BrandLogo.wordmark({super.key}) : size = 36, _kind = _Kind.wordmark;

  const BrandLogo.full({super.key, this.size = 200}) : _kind = _Kind.full;

  static const symbolAsset = 'assets/logo/logo_simbolo.png';
  static const fullAsset = 'assets/logo/logo_completo.png';

  static const _palette = AppPalette.light;

  final double size;
  final _Kind _kind;

  @override
  Widget build(BuildContext context) {
    return switch (_kind) {
      _Kind.full => Semantics(
          label: 'Mascoti, Tu Veterinario Digital',
          image: true,
          child: Container(
            width: size,
            padding: EdgeInsets.all(size * 0.08),
            decoration: BoxDecoration(
              color: _palette.surface,
              borderRadius: BorderRadius.circular(size / 8),
            ),
            child: Image.asset(fullAsset, excludeFromSemantics: true, filterQuality: FilterQuality.medium),
          ),
        ),
      _Kind.mark => Semantics(
          label: 'Mascoti',
          image: true,
          child: Container(
            width: size,
            height: size,
            padding: EdgeInsets.all(size * 0.12),
            decoration: BoxDecoration(
              color: _palette.surface,
              borderRadius: BorderRadius.circular(size / 4),
            ),
            child: Image.asset(symbolAsset, excludeFromSemantics: true, filterQuality: FilterQuality.medium),
          ),
        ),
      _Kind.wordmark => Container(
          height: size,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: _palette.surface,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Image.asset(symbolAsset,
                  height: 26, excludeFromSemantics: true, filterQuality: FilterQuality.medium),
              const SizedBox(width: 6),
              Text(
                'Mascoti',
                style: TextStyle(
                  color: _palette.primary,
                  fontWeight: FontWeight.w800,
                  fontSize: 16,
                ),
              ),
            ],
          ),
        ),
    };
  }
}

enum _Kind { mark, wordmark, full }
