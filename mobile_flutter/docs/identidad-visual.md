# FungiColombia · Identidad visual

Una guía colombiana de campo con una identidad minimalista. El símbolo original
reduce un hongo a dos formas separadas: sombrero y pie. Funciona a un solo color,
sin detalles finos, sombras ni texturas. No representa una especie concreta.

## Archivos de marca

- [Logo horizontal editable](../assets/brand/logo.svg).
- [Símbolo editable](../assets/brand/symbol.svg).
- [Ícono maestro SVG](../assets/brand/launcher.svg).
- [Ícono maestro PNG de 1024 px](../assets/brand/launcher.png).
- La interfaz dibuja la misma geometría en `FungiMark`, sin dependencias gráficas.

El ícono tiene fondo verde opaco y símbolo marfil, centrado dentro del área segura
de las máscaras de launcher. Android incluye ícono adaptativo y capa monocroma
para íconos temáticos. También se actualizaron los catálogos existentes de iOS,
macOS, Windows y web.

## Sistema visual

El tema único está en `lib/theme/app_theme.dart`.

| Uso | Color |
| --- | --- |
| Marca, navegación y acciones | Bosque `#163E32` |
| Texto principal | Tinta `#202E28` |
| Texto secundario | Musgo `#536258` |
| Fondo | Papel `#F7F5ED` |
| Tarjetas y texto sobre bosque | Marfil `#FFFEF9` |
| Superficies secundarias | Niebla `#E7EDE3` |
| Acento | Ocre `#E6B85C` |
| Alertas | Terracota `#9D2F23` sobre `#FFEDE6` |

Contrastes calculados por luminancia relativa: tinta/papel **12,97:1**,
bosque/marfil **11,75:1**, texto secundario/papel **5,91:1** y alerta/fondo
de alerta **6,46:1**. El ocre se reserva para acentos sobre bosque.

Tipografía nativa sin descargas de fuentes. Títulos con peso alto, nombres
científicos en cursiva y párrafos con interlineado amplio. Botones principales
de al menos 54 px de alto, controles de al menos 48 px y contenido centrado
con un ancho máximo de 760 px. El contenido respeta el tamaño de texto del
sistema; la marca del encabezado se ajusta al espacio disponible.

Las alertas incluyen texto e íconos además de color. La app utiliza español
colombiano en sus controles Material y presenta fechas de bitácora en español.

## Pantallas

- **Escáner:** captura o galería, consejos breves, estados de análisis y error,
  alertas prioritarias, candidatos, corrección de etiqueta y guardado.
- **Guía:** búsqueda con soporte de tildes, filtros, resultados y recuperación
  de búsquedas sin coincidencias. Las etiquetas no confirman comestibilidad.
- **Ficha:** identidad de especie, seguridad, presencia en Colombia y registros
  fotográficos del catálogo. El símbolo de marca no sustituye una fotografía.
- **Bitácora:** recuento, consentimiento para futuros hallazgos, exportación
  CSV/ZIP, registros y eliminación con confirmación. Una exportación cancelada
  no marca los aportes como exportados.

## Regenerar íconos

Desde `mobile_flutter`, con Python, Pillow, Playwright y Microsoft Edge instalados:

```powershell
python tool/generate_brand_icons.py
```

El script rasteriza el SVG local, genera los tamaños nativos y escribe el ICO.
No accede a servicios externos. Los SVG de Android conservan la misma geometría;
si se cambia el símbolo, actualizar también `ic_launcher_foreground.xml` y
`FungiMark`.

## Verificación

- `flutter analyze`: sin incidencias.
- `flutter test`: las siete pruebas existentes pasan, sin modificarlas.
- Revisión adicional con servicios simulados: búsqueda vacía y limpieza de
  filtros, navegación a una ficha, alerta de análisis, guardado y eliminación.
- Las cuatro pantallas se revisaron a 320 × 568 con texto al 160 % y a
  1000 × 900, sin desbordamientos reportados por Flutter.
- Los SHA-256 de `lib/services/`, `lib/models/`, `assets/models/` y
  `test/widget_test.dart` coinciden antes y después del rediseño.
