# 0087 — La limpieza termina los worktrees que quedaron borrados a medias

Estado: aceptado (2026-12-30, pedido de Loren). Ajusta 0065, 0075 y 0080.

## Contexto

En Windows no se puede borrar un archivo en uso ni la carpeta donde corre un proceso. Un `node dist/index.js` con el
directorio de trabajo adentro del worktree no nombra la carpeta en su línea de comandos, así que `worktree-frenar.sh` no lo veía: el
borrado empezaba, sacaba casi todo y fallaba. Pasó el 2026-12-28 y el 2026-12-29. Lo que quedaba no se iba nunca:

- con `.git`, la limpieza veía miles de archivos borrados como «cambios sin commitear» y lo conservaba;
- sin `.git`, la carpeta tenía algo más que caché y no se tocaba. Con solo caché, en Windows tampoco: no se podía saber si algo corría.

## Decisión

- **Antes de borrar, en Windows, `worktree-frenar.sh --listar` prueba renombrar la carpeta** y le devuelve el nombre. Windows no
  lo deja si es el directorio de trabajo de un proceso. Si falla, no se empieza a borrar.
- **La limpieza termina un borrado a medias** solo si no hay nada que perder: cada archivo que queda, fuera de la caché, está en el
  historial de la base, es igual al de la misma ruta del repo principal (el `.env` copiado) o es caché. Vale para un worktree mergeado
  cuyos únicos cambios son archivos borrados y para una carpeta `<repo>-*` que ya no es worktree.
- Con un solo archivo propio o distinto no se borra nada y se avisa cuáles son.
- Sigue igual lo de 0075: un worktree sin PR mergeado que no tiene nada propio solo se avisa.

## Consecuencias

- Una corrida cortada a la mitad (la carpeta de dependencias tarda) la termina la siguiente.
- En un worktree ya mergeado, haber borrado archivos sin commitear no lo conserva: siguen en el historial.
- Un editor con la carpeta abierta puede trabar el cambio de nombre: se avisa como en uso y se borra en otra sesión.
- La primera carpeta a medias de cada repo suma unos 2 segundos, por leer el historial de la base.
