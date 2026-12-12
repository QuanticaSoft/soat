# soat-gateway (Raspberry Pi)

Recibe cada lectura de la app (a través del PHP del hosting), la guarda en PostgreSQL con sus
fotos y la vuelve a leer con Gemini. Corre en una Raspberry Pi junto a otros servicios, **sin
compartir nada con ellos**: base `soat`, rol `soat_gateway`, proceso PM2 `soat-gateway`, puerto
`4200` y túnel `soat-tunnel` propios.

```
App ──HTTPS──▶ hosting /soat/*.php ──127.0.0.1:4200──▶ túnel SSH inverso ──▶ soat-gateway ──▶ Gemini
                                                                                  └──▶ Postgres "soat"
```

El hosting no está en la tailnet: el túnel lo abre la Pi hacia el hosting (`ssh -4 -R`), así que
no hacen falta IP pública ni puertos abiertos en la red de la Pi. Tailscale solo se usa para
administrar la Pi desde la Mac.

Los comandos usan estas variables (no se versionan datos de la infraestructura):

```bash
PI=usuario@ip-tailscale-de-la-pi       # acceso de administración a la Pi
HOSTING=usuario@host-del-hosting       # destino del túnel (ssh)
```

## Endpoints (solo `127.0.0.1`, con `Authorization: Bearer $SOAT_GATEWAY_API_KEY`)

| Método | Ruta | Uso |
|---|---|---|
| POST | `/gateway/lecturas` | `{photoBase64, cropBase64, mimeType, mlkit:{plate, rawText, corrections, elapsedMs}, appVersion}` → `{status:'ok', id, llm:{plate, model, elapsedMs, error}}` |
| POST | `/gateway/lecturas/:id/confirmar` | `{finalPlate}` → `ok` / `notFound` |
| GET | `/gateway/lecturas?limit&offset` | listado + resumen de aciertos (para `revisar.php`) |
| GET | `/gateway/lecturas/:id/imagen/:tipo` | `foto` o `recorte` (JPEG) |
| GET | `/gateway/health` | sin auth, solo `{status:'ok'}` |

## Instalación (una sola vez)

### 1. Base de datos (en la Pi)

```bash
sudo -u postgres createuser --pwprompt soat_gateway   # guarda la contraseña para el .env
sudo -u postgres createdb --owner=soat_gateway soat
psql -h 127.0.0.1 -U soat_gateway -d soat -f ~/soat-gateway/schema.sql
```

### 2. Código y dependencias

Desde la Mac (raíz del repo):

```bash
rsync -avz --delete --exclude node_modules --exclude .env \
  gateway/ $PI:~/soat-gateway/
```

En la Pi:

```bash
cd ~/soat-gateway
cp .env.example .env && chmod 600 .env   # completar PGPASSWORD, SOAT_GATEWAY_API_KEY y GEMINI_API_KEY
npm install --omit=dev
pm2 start ecosystem.config.cjs && pm2 save
curl -s http://127.0.0.1:4200/gateway/health   # → {"status":"ok"}
```

`SOAT_GATEWAY_API_KEY` se genera con `openssl rand -base64 32` y se copia también a
`gateway_api_key` en `config.local.php` del hosting.

### 3. Túnel SSH inverso (`soat-tunnel`)

En la Pi, una llave propia para este túnel (no se reutiliza ninguna otra):

```bash
ssh-keygen -t ed25519 -N '' -C soat-tunnel -f ~/.ssh/soat_tunnel_key
cat ~/.ssh/soat_tunnel_key.pub
```

En el hosting, agregar esa llave pública a `~/.ssh/authorized_keys` **restringida** para que
solo pueda publicar el puerto 4200:

```
restrict,port-forwarding,permitlisten="127.0.0.1:4200",command="/bin/false" ssh-ed25519 AAAA... soat-tunnel
```

`restrict` y `permitlisten` limitan los reenvíos, pero **no** impiden ejecutar comandos: sin
`command="/bin/false"` la llave abre una shell. El túnel usa `-N`, así que el comando forzado no
le afecta. Comprobar desde la Pi:

```bash
ssh -i ~/.ssh/soat_tunnel_key $HOSTING echo hola              # no debe imprimir "hola"
ssh -N -i ~/.ssh/soat_tunnel_key -R 127.0.0.1:4300:127.0.0.1:4200 $HOSTING   # debe fallar
```

El hosting bloquea SSH por un rato si recibe muchas conexiones seguidas: agrupar los comandos
en una sola sesión.

En la Pi:

```bash
# HOSTING=usuario@host-del-hosting (ver arriba)
sed -e "s/__PI_USER__/$USER/g" -e "s/__HOSTING_SSH__/$HOSTING/" \
  ~/soat-gateway/deploy/soat-tunnel.service | sudo tee /etc/systemd/system/soat-tunnel.service
sudo systemctl daemon-reload
sudo systemctl enable --now soat-tunnel
systemctl status soat-tunnel
```

Verificar desde el hosting: `curl -s http://127.0.0.1:4200/gateway/health`.

### 4. Respaldo diario (03:45, disco USB, 30 días)

```bash
sed "s/__PI_USER__/$USER/g" ~/soat-gateway/deploy/backup/soat-backup.service \
  | sudo tee /etc/systemd/system/soat-backup.service
sudo cp ~/soat-gateway/deploy/backup/soat-backup.timer /etc/systemd/system/
sudo systemctl daemon-reload
sudo systemctl enable --now soat-backup.timer
sudo systemctl start soat-backup.service && journalctl -u soat-backup -n 5
```

## Actualizar

```bash
rsync -avz --delete --exclude node_modules --exclude .env \
  gateway/ $PI:~/soat-gateway/
ssh $PI 'cd ~/soat-gateway && npm install --omit=dev && pm2 restart soat-gateway'
```

## Tests

```bash
cd gateway && npm test
```
