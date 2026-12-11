# Roadmap v2 — Próximas Especies Comunes en Colombia y Mejoras Técnicas

## 1. Especies Candidatas de Colombia para Ampliar en v2 (de 28 -> 66 clases)

> **Estado actual (11 de diciembre de 2026):** Catálogo ampliado de **66 especies** listo en [`ml_pipeline/especies_colombia_v2_66.json`](ml_pipeline/especies_colombia_v2_66.json) y cuaderno de entrenamiento rápido listo en [`ml_pipeline/Colab_Train_v2_66_FungiColombia.ipynb`](ml_pipeline/Colab_Train_v2_66_FungiColombia.ipynb) (entrena **YOLOv8s-Cls** reutilizando el caché de 51 especies ya guardado en Drive con `--only-missing` y `--max-side 512`).

Las primeras **23 especies** nuevas (sumadas a las 28 de v1 -> **51 especies**, ya entrenadas con `88.58%` Top-1 y `96.09%` Recall Bioseguridad Top-3) y las **15 especies adicionales** (-> **66 especies**) provienen directamente del conteo verificado en **GBIF Colombia (`country=CO`, `mediaType=StillImage`)**:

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

### B. Especies de pinares, materas, bioseguridad y agroindustria sumadas en v2
- ***Suillus luteus*** (CO=34 — Hongo de pino muy abundante en pinares de Boyacá, Cundinamarca, Antioquia y Valle).
- ***Leucocoprinus birnbaumii*** (CO=42 — Hongo amarillo de matera muy frecuente en hogares; **alerta de bioseguridad** por toxicidad gastrointestinal).
- ***Amanita phalloides*** (Oronja verde / Cicuta verde — especie mortal de alta prioridad toxicológica; **alerta de bioseguridad**).
- ***Agaricus bisporus*** (CO=8 — Champiñón común de consumo masivo en Colombia).
- ***Lentinula edodes*** (CO=6 — Shiitake de cultivo comercial en expansión en Colombia).
- ***Trametes villosa*** (CO=21) y ***Stereum ostrea*** (CO=13) (políporos/corticioides muy frecuentes en fincas, útiles además para evitar falsos positivos con *Trametes versicolor*).
- ***Cyathus striatus*** (CO=33 — "nidito de pájaro", muy fotografiado en potreros y jardines).

### C. 15 macrohongos frecuentes adicionales en GBIF Colombia (`51 -> 66` clases)
- ***Morchella gracilis*** (CO=185 — Colmenilla andina; tóxica cruda, requiere cocción).
- ***Leratiomyces ceres*** (CO=176 — Cabeza roja de mantillo, muy abundante en parques urbanos).
- ***Tremella mesenterica*** (CO=43 — Mantequilla de bruja).
- ***Lycoperdon perlatum*** (CO=42 — Pedo de lobo).
- ***Panaeolus papilionaceus*** (CO=41 — Hongo campana de potrero).
- ***Laccaria laccata*** (CO=40), ***Cubamyces menziesii*** (CO=40), ***Xeromphalina tenuipes*** (CO=38), ***Panellus pusillus*** (CO=37), ***Auricularia fuscosuccinea*** (CO=34), ***Cordyceps tenuipes*** (CO=33), ***Marasmius berteroi*** (CO=33), ***Stereum hirsutum*** (CO=32), ***Amanita xylinivolva*** (CO=31 — **alerta de bioseguridad**) y ***Trogia cantharelloides*** (CO=31).

---

## 2. Mejoras Técnicas Planeadas para v2
1. **[LISTO en v2] Aceleración de entrenamiento en Colab Pro:** descarga incremental `--only-missing`, pre-redimensionado a `512 px` (`--max-side 512`), copia paralela al SSD NVMe local `/content/dataset_colombia_66c` y `amp=True` en `YOLOv8s-Cls`.
2. **Calibración empírica del umbral Open-Set (`tau`):** evaluar sobre fotos reales de objetos/plantas/hojarasca recolectadas con el pipeline colaborativo para fijar `tau` óptimo (probablemente entre `0.75` y `0.85`).
3. **Pulido visual (UI/UX):** miniaturas de referencia offline para cada especie en la Guía.
4. **[COMPLETADO en v1.0.0] Compilación para iPhone (iOS):** workflow en GitHub Actions (`macos-latest`) generando `FungiColombia-iOS-unsigned.ipa` conectada a Supabase para instalar con Sideloadly/AltStore.
5. **[COMPLETADO] Sincronización automática en la nube (Supabase):** subida automática en segundo plano mediante `connectivity_plus` hacia `fungi-colombia` (`public.contributions` + bucket privado `fungi-contributions` con RLS).
