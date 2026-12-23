# Lo que cambia de settings.base.json en Windows (Git Bash). install.sh lo aplica solo ahí; Linux y macOS no lo ven (ADR 0080).
# - BASH_COMPAT 5.0: un here-string (<<<) va por archivo temporal y no por un pipe. Por pipe, el bash de Git se
#   cuelga para siempre cuando el texto pesa entre 65536 y unos 65650 bytes. Vale para todos los hooks.
# - timeout de SessionStart: el de Claude Code es de 600 s, y la sesión espera a esos hooks.
.env.BASH_COMPAT = "5.0"
| (.hooks.SessionStart[].hooks[].timeout) = 60
