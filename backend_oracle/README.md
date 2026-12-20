# FungiColombia — Backend para Oracle Cloud Always Free

Backend ligero compatible con **ARM64 (Ampere A1)** y **AMD64** que aprovecha los **200 GB** de almacenamiento de Oracle Cloud Always Free para:

1. **Landing Page pública (`/`):** enlace directo de descarga del APK y guía de instalación en 3 pasos.
2. **Política de Privacidad pública HTTPS (`/privacy`):** requisito obligatorio para publicar en Google Play Store.
3. **API de aportes voluntarios (`POST /api/v1/contributions`):** guarda fotos en `./data/uploads` y metadatos en SQLite WAL (`./data/fungicolombia.db`) sin límite de 1 GB ni pausas automáticas.
4. **Panel privado de curación micológica (`/admin`):** protegido con HTTP Basic Auth (`ADMIN_USER` / `ADMIN_PASSWORD`) para aprobar, corregir especie o rechazar aportes en 1 clic y exportar `manifest.csv` listo para Colab v3.

---

## Despliegue en 5 minutos en tu VPS de Oracle Cloud

1. **Abrir puertos `80` y `443`** en:
   - Oracle Cloud Console → *VCN → Security Lists → Ingress Rules* (`0.0.0.0/0` TCP `80, 443`).
   - En la VM (Ubuntu):
     ```bash
     sudo iptables -I INPUT 6 -m state --state NEW -p tcp --dport 80 -j ACCEPT
     sudo iptables -I INPUT 6 -m state --state NEW -p tcp --dport 443 -j ACCEPT
     sudo netfilter-persistent save
     ```
2. **Clonar el repo y configurar `.env`:**
   ```bash
   git clone https://github.com/Luxury213/FungiColombia-App.git
   cd FungiColombia-App/backend_oracle
   cp .env.example .env
   nano .env   # Ajusta DOMAIN, ADMIN_USER, ADMIN_PASSWORD y CONTACT_EMAIL
   ```
3. **Levantar con Docker Compose:**
   ```bash
   docker compose up -d --build
   ```
4. **Verificar:**
   - `https://TU_DOMINIO/health` → `{"status":"ok", ...}`
   - `https://TU_DOMINIO/` → Landing Page + botón descarga APK
   - `https://TU_DOMINIO/privacy` → Política de Privacidad HTTPS
   - `https://TU_DOMINIO/admin` → Panel privado de curación
