function Get-RegenerationTaskPlan {
    <# Plan de la tarea programada (puro, sin tocar el sistema). #>
    param(
        [string]$ContentPath, [string]$OutputPath, [string]$TaskName,
        [int]$IntervalMinutes, [string]$StartTime, [int]$DurationHours, [bool]$WeekdaysOnly
    )
    $psd1 = Join-Path $script:ModuleRoot 'IsoPortal.psd1'
    $q = { param($s) "'" + ([string]$s).Replace("'", "''") + "'" }
    $cmd = "Import-Module {0} -Force; New-CompliancePortal -ContentPath {1} -OutputPath {2} | Out-Null" -f (& $q $psd1), (& $q $ContentPath), (& $q $OutputPath)
    $argStr = '-NoProfile -ExecutionPolicy Bypass -Command "{0}"' -f $cmd.Replace('"', '\"')
    $days = if ($WeekdaysOnly) { 'lunes a viernes' } else { 'todos los días' }
    return [pscustomobject]@{
        TaskName        = $TaskName
        Execute         = 'powershell.exe'
        Arguments       = $argStr
        StartTime       = $StartTime
        IntervalMinutes = $IntervalMinutes
        DurationHours   = $DurationHours
        WeekdaysOnly    = $WeekdaysOnly
        Description     = "Regenera el portal de cumplimiento ISO 27001 cada $IntervalMinutes min desde las $StartTime ($days). No envía nada."
        ContentPath     = $ContentPath
        OutputPath      = $OutputPath
    }
}

function Invoke-TaskRegistration {
    <# Unica funcion que toca el Programador de tareas de Windows. Las pruebas la sustituyen por un mock. #>
    param([Parameter(Mandatory)]$Plan, [switch]$Remove)
    if (-not (Get-Command Register-ScheduledTask -ErrorAction SilentlyContinue)) {
        throw 'El Programador de tareas solo esta disponible en Windows (modulo ScheduledTasks).'
    }
    if ($Remove) {
        Unregister-ScheduledTask -TaskName $Plan.TaskName -Confirm:$false -ErrorAction Stop
        return
    }
    $action = New-ScheduledTaskAction -Execute $Plan.Execute -Argument $Plan.Arguments
    $rep = (New-ScheduledTaskTrigger -Once -At $Plan.StartTime -RepetitionInterval (New-TimeSpan -Minutes $Plan.IntervalMinutes) -RepetitionDuration (New-TimeSpan -Hours $Plan.DurationHours)).Repetition
    if ($Plan.WeekdaysOnly) {
        $trigger = New-ScheduledTaskTrigger -Weekly -DaysOfWeek Monday, Tuesday, Wednesday, Thursday, Friday -At $Plan.StartTime
    } else {
        $trigger = New-ScheduledTaskTrigger -Daily -At $Plan.StartTime
    }
    $trigger.Repetition = $rep
    $settings = New-ScheduledTaskSettingsSet -StartWhenAvailable -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -MultipleInstances IgnoreNew -ExecutionTimeLimit (New-TimeSpan -Minutes 20)
    $user = [System.Security.Principal.WindowsIdentity]::GetCurrent().Name
    $principal = New-ScheduledTaskPrincipal -UserId $user -LogonType Interactive -RunLevel Limited
    Register-ScheduledTask -TaskName $Plan.TaskName -Action $action -Trigger $trigger -Settings $settings -Principal $principal -Description $Plan.Description -Force | Out-Null
}

function Register-PortalRegeneration {
    <#
    .SYNOPSIS
    Programa (o retira con -Unregister) la regeneracion periodica del portal en el Programador de tareas de Windows.
    .DESCRIPTION
    Soporta -WhatIf y -Confirm: con -WhatIf solo muestra el plan y no toca el sistema.
    La tarea corre con el usuario actual, sin privilegios elevados, y solo regenera el HTML (no envia nada).
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Medium')]
    param(
        [Parameter(Mandatory)][string]$ContentPath,
        [Parameter(Mandatory)][string]$OutputPath,
        [string]$TaskName = 'IsoPortal-Regenerar',
        [ValidateRange(5, 1440)][int]$IntervalMinutes = 30,
        [string]$StartTime = '07:00',
        [ValidateRange(1, 24)][int]$DurationHours = 12,
        [switch]$IncludeWeekends,
        [switch]$Unregister
    )
    $content = [System.IO.Path]::GetFullPath($ContentPath)
    $output = [System.IO.Path]::GetFullPath($OutputPath)
    $plan = Get-RegenerationTaskPlan -ContentPath $content -OutputPath $output -TaskName $TaskName -IntervalMinutes $IntervalMinutes -StartTime $StartTime -DurationHours $DurationHours -WeekdaysOnly (-not $IncludeWeekends)
    if ($Unregister) {
        if ($PSCmdlet.ShouldProcess($TaskName, 'Retirar la tarea programada')) { Invoke-TaskRegistration -Plan $plan -Remove }
        return $plan
    }
    if ($PSCmdlet.ShouldProcess($TaskName, "Registrar tarea programada (cada $IntervalMinutes min desde las $StartTime)")) {
        Invoke-TaskRegistration -Plan $plan
    }
    return $plan
}
