# Go Café

Sistema de producción de Go Café: control de materia prima, órdenes de clientes, producción propia (Gourmet/Blend) e inventario.

- `frontend/` — React + Vite + TypeScript.
- `backend/` — API en Express + TypeScript + Prisma (PostgreSQL).
- `docker-compose.yml` — levanta Postgres, para no tener que instalarlo a mano.

## Requisitos (una sola vez por máquina)
- [Node.js 20+](https://nodejs.org/)
- [Docker Desktop](https://www.docker.com/products/docker-desktop/) (solo se usa para la base de datos)

No se necesita instalar Postgres, ni ninguna librería del sistema por separado — todo lo demás lo resuelve `npm install` en cada carpeta.

## Puesta en marcha

```bash
git clone <url-del-repo>
cd GoCafe

# 1) Base de datos
cp .env.example .env
docker compose up -d

# 2) Backend
cd backend
cp .env.example .env
# Abre .env y define JWT_SECRET, SEED_USERNAME y SEED_PASSWORD (elige tú los valores, no los compartas por chat).
npm install
npx prisma migrate dev --name init
npm run seed
npm run dev            # http://localhost:4000

# 3) Frontend (en otra terminal)
cd frontend
npm install
npm run dev            # http://localhost:5173
```

Con eso, `docker compose down` apaga la base de datos (los datos quedan guardados en un volumen; `docker compose down -v` sí los borra).

## Uso diario
Una vez hecha la puesta en marcha, para encender el sistema basta con ejecutar **`iniciar-gocafe.bat`** (doble clic). Abre Docker si hace falta, enciende la base de datos y abre el backend y el frontend en sus propias ventanas. Para apagar, se cierran las ventanas "GoCafe - Backend" y "GoCafe - Frontend".

**Desde una tablet o celular:** con la computadora encendida y en el mismo Wi-Fi, abrir `http://<IP-de-la-computadora>:5173`; el script muestra la dirección exacta al terminar. Vite escucha en la red local y reenvía `/api` al backend (ver `frontend/vite.config.ts`), así que no hace falta configurar nada en el dispositivo.


## Respaldos de la base de datos
- **Respaldar:** doble clic en **`respaldar-gocafe.bat`**. Guarda `backups\gocafe_AAAA-MM-DD_HHMMSS.dump`, comprueba que el archivo se pueda leer y borra los de más de 30 días. Si Docker está apagado, lo enciende. Todo queda anotado en `backups\respaldos.log`.
- **Copia fuera de la computadora:** define `BACKUP_COPIA_DIR` en el `.env` de la raíz (por ejemplo una carpeta de OneDrive) y cada respaldo se copia también ahí. Sin eso, si se daña el disco se pierden la base y los respaldos a la vez.
- **Automático:** ejecuta una sola vez `powershell -ExecutionPolicy Bypass -File scripts\programar-respaldo.ps1` desde la raíz del repo. Crea la tarea de Windows "GoCafe - Respaldo diario", que respalda todos los días a las 21:00; si la PC está apagada a esa hora, el respaldo se hace al encenderla.
- **Restaurar:** cierra la ventana "GoCafe - Backend" y haz doble clic en **`restaurar-gocafe.bat`**. Elige el respaldo de la lista y escribe `SI`. Antes de reemplazar nada guarda un respaldo del estado actual (`..._antes-de-restaurar.dump`), por si hay que deshacerlo.
- Para probar un respaldo sin tocar la base real: `powershell -ExecutionPolicy Bypass -File scripts\restaurar-db.ps1 -Archivo backups\<archivo>.dump -Base gocafe_prueba -Forzar`.
- **Nunca** uses "Reset to factory defaults" en Docker Desktop ni `docker compose down -v` sin un respaldo reciente: los dos borran el volumen con todos los datos.

## Por qué así, y no de otra forma
- **Docker solo para Postgres**: es la única pieza que, si no se dockeriza, obliga a instalar y versionar a mano un motor de base de datos en cada máquina. El backend y el frontend corren nativos con `npm run dev` porque así el hot-reload es más rápido, sobre todo en Windows.
- **`package-lock.json` va commiteado** en ambos proyectos — usa `npm ci` en vez de `npm install` si quieres una instalación estrictamente igual a la del lockfile (por ejemplo en CI).
- **Nunca subas tu `.env`** — cada quien copia `.env.example` y pone sus propios valores. Lo único compartido entre ustedes dos debe acordarse por fuera del repo (no por chat de IA ni por commit).

## Estado del modelo de datos
El esquema completo vive en `backend/prisma/schema.prisma`. Cubre: clientes, órdenes, producción (Gourmet y Blend, con sus tuestes), inventario (stock, umbrales, Kardex) y un único usuario administrador. Ver `backend/README.md` para el detalle de cada módulo de la API.
