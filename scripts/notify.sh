#!/usr/bin/env bash
# notify.sh <título> <texto> - aviso de escritorio de stack-sync y sus agentes: notify-send en Linux, un toast en
# Windows (Git Bash, ADR 0080). Sin ninguno de los dos no hace nada; nunca falla.
title="${1:-}" body="${2:-}"
if command -v notify-send >/dev/null 2>&1; then
  notify-send "$title" "$body" 2>/dev/null
elif case "${OSTYPE:-}" in msys* | cygwin*) true ;; *) false ;; esac && command -v powershell.exe >/dev/null 2>&1; then
  # el texto va por variables de entorno, nunca interpolado en el script de PowerShell; el AppID es el de
  # PowerShell porque Windows no muestra el toast de un AppID que no está registrado
  NOTIFY_TITLE="$title" NOTIFY_BODY="$body" powershell.exe -NoProfile -NonInteractive -Command '
    $null = [Windows.UI.Notifications.ToastNotificationManager, Windows.UI.Notifications, ContentType = WindowsRuntime]
    $t = [Windows.UI.Notifications.ToastNotificationManager]::GetTemplateContent([Windows.UI.Notifications.ToastTemplateType]::ToastText02)
    $x = $t.GetElementsByTagName("text")
    $null = $x.Item(0).AppendChild($t.CreateTextNode($env:NOTIFY_TITLE))
    $null = $x.Item(1).AppendChild($t.CreateTextNode($env:NOTIFY_BODY))
    $id = "{1AC14E77-02E7-4E5D-B744-2EB1AE5198B7}\WindowsPowerShell\v1.0\powershell.exe"
    [Windows.UI.Notifications.ToastNotificationManager]::CreateToastNotifier($id).Show([Windows.UI.Notifications.ToastNotification]::new($t))
  ' >/dev/null 2>&1
fi
exit 0
