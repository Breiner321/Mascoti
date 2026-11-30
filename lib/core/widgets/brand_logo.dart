import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Logo de Mascoti (perro y gato con corazón): `assets/logo/`, con fondo
/// transparente.
/// - [BrandLogo.full]: logo completo con "MASCOTI · Tu Veterinario Digital"
///   (bienvenida). En modo oscuro usa la versión con el contorno y el texto
///   en lila claro, para que se lean sobre el fondo oscuro.
/// - [BrandLogo.mark]: solo el símbolo (encabezado angosto).
/// - [BrandLogo.wordmark]: símbolo y "Mascoti" (encabezado).
class BrandLogo extends StatelessWidget {
  const BrandLogo.mark({super.key, this.size = 96}) : _kind = _Kind.mark;

  const BrandLogo.wordmark({super.key}) : size = 36, _kind = _Kind.wordmark;

  const BrandLogo.full({super.key, this.size = 200}) : _kind = _Kind.full;

  static const symbolAsset = 'assets/logo/logo_simbolo.png';
  static const fullAsset = 'assets/logo/logo_completo.png';
  static const fullDarkAsset = 'assets/logo/logo_completo_oscuro.png';

  final double size;
  final _Kind _kind;

  @override
  Widget build(BuildContext context) {
    // Paleta activa (modo oscuro u oscuro de alto contraste).
    final dark = AppColors.palette.isDark;
    return switch (_kind) {
      _Kind.full => Semantics(
          label: 'Mascoti, Tu Veterinario Digital',
          image: true,
          child: SizedBox(
            width: size,
            child: Image.asset(dark ? fullDarkAsset : fullAsset,
                excludeFromSemantics: true, filterQuality: FilterQuality.medium),
          ),
        ),
      _Kind.mark => Semantics(
          label: 'Mascoti',
          image: true,
          child: SizedBox.square(
            dimension: size,
            child: Image.asset(symbolAsset,
                excludeFromSemantics: true, filterQuality: FilterQuality.medium),
          ),
        ),
      _Kind.wordmark => SizedBox(
          height: size,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Image.asset(symbolAsset,
                  height: size, excludeFromSemantics: true, filterQuality: FilterQuality.medium),
              const SizedBox(width: 6),
              Text(
                'Mascoti',
                style: TextStyle(
                  color: AppColors.onPrimary,
                  fontWeight: FontWeight.w800,
                  fontSize: 18,
                ),
              ),
            ],
          ),
        ),
    };
  }
}

enum _Kind { mark, wordmark, full }
