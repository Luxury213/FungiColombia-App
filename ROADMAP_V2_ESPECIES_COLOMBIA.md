# Roadmap v2 — Próximas Especies Comunes en Colombia y Mejoras Técnicas

## 1. Especies Candidatas de Colombia para Ampliar en v2 (de 28 -> 50+ clases)

Las siguientes especies provienen directamente del conteo verificado en **GBIF Colombia (`country=CO`, `mediaType=StillImage`)** que quedaron fuera de la v1 (excluyendo líquenes), más especies agroindustriales muy frecuentes en el país:

### A. Macrohongos frecuentes verificados en GBIF Colombia (`country=CO`)
| Especie científica | Fotos en CO (GBIF) | Fotos Globales (GBIF) | Grupo / Interés en Colombia |
| :--- | ---: | ---: | :--- |
| *Psilocybe hoogshagenii* | 131 | 238 | Psicoactivo / Alerta de bioseguridad en zonas húmedas |
| *Dacrymyces spathularius* | 123 | 7,159 | Hongo gelatinoso naranja muy frecuente en madera húmeda |
| *Calycina claroflava* | 116 | 1,265 | Pequeño ascomiceto amarillo sobre madera en descomposición |
| *Leucocoprinus fragilissimus* | 99 | 3,335 | Sombrilla frágil amarilla en jardines y materas tropicales |
| *Lentinus crinitus* | 87 | 2,702 | Hongo embudo piloso muy común en troncos de tierra caliente |
| *Irpex rosettiformis* | 73 | 897 | Políporo blanco común en ramas caídas |
| *Marasmius haematocephalus* | 72 | 1,210 | Sombrillita rojo-vinotinto muy visible en hojarasca húmeda |
| *Cyptotrama asprata* | 64 | 2,918 | Hongo amarillo erizado frecuente en madera en bosques |
| *Phillipsia domingensis* | 62 | 595 | Copa carnosa morada/rosada común en bosques neotropicales |
| *Earliella scabrosa* | 59 | 1,602 | Políporo rojizo/oscuro muy común en troncos de finca |
| *Oudemansiella cubensis* | 58 | 573 | Hongo blanco sobre madera en descomposición |
| *Candolleomyces candolleanus* | 48 | 13,269 | Muy común en céspedes, parques y jardines urbanos |
| *Panus strigellus* | 47 | 351 | Hongo coriáceo en embudo sobre madera tropical |
| *Aseroe rubra* | 46 | 7,534 | Hongo estrella rojo (pariente de *Clathrus*) en jardines/bosques |
| *Leucocoprinus cretaceus* | 43 | 1,555 | Hongo blanco escamoso frecuente en sustratos ricos/compost |

### B. Especies de agroindustria, mercado y fincas colombianas a sumar
- ***Agaricus bisporus*** (Champiñón común — consumo masivo en Colombia).
- ***Lentinula edodes*** (Shiitake — cultivo comercial en expansión en Cundinamarca y Antioquia).
- ***Trametes villosa*** y ***Stereum ostrea*** (políporos/corticioides muy frecuentes en fincas, útiles además para evitar falsos positivos con *Trametes versicolor*).
- ***Cyathus striatus*** / ***Cyathus stercoreus*** ("niditos de pájaro", muy fotografiados en potreros y jardines).
- **Clase negativa explícita (`OOD / No_Hongo`):** fotos reales de suelo, hojas, corteza y pasto recolectadas con el botón de contribución para calibrar el umbral Open-Set.

---

## 2. Mejoras Técnicas Planeadas para v2
1. **Aceleración de entrenamiento en Colab Pro (de ~2 h a ~8 min):** pre-redimensionar las fotos descargadas de GBIF/iNaturalist a máximo `512 px` una sola vez y entrenar con FP16 (`AMP`).
2. **Calibración empírica del umbral Open-Set (`tau`):** evaluar sobre fotos reales de objetos/plantas/hojarasca para fijar `tau` óptimo (probablemente entre `0.75` y `0.85`).
3. **Pulido visual (UI/UX):** miniaturas de referencia offline para cada especie en la Guía, ícono propio de la app y consejos visuales de captura (sombrero + láminas + base).
4. **Compilación para iPhone (iOS):** agregar workflow en GitHub Actions (`macos-latest`) para generar `.ipa` sin firma instalable vía Sideloadly/AltStore (o firma Apple Developer).
5. **Sincronización opcional en la nube (Supabase):** subir en lote las fotos del Dataset ZIP cuando haya Wi-Fi con cola de validación humana antes de reentrenar.
