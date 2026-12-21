#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0.0' }

BeforeAll {
    $script:Repo = Split-Path -Parent $PSScriptRoot
    Import-Module (Join-Path $script:Repo 'src/IsoPortal.psd1') -Force
    $script:Content = Join-Path ([System.IO.Path]::GetTempPath()) 'ipg-no-existe-contenido'
    $script:Output = Join-Path ([System.IO.Path]::GetTempPath()) 'ipg-no-existe-salida.html'
}

Describe 'Register-PortalRegeneration' {
    BeforeEach {
        # Ninguna prueba toca el Programador de tareas: la unica funcion que lo hace se sustituye por un mock.
        Mock -ModuleName IsoPortal Invoke-TaskRegistration {}
    }
    It 'con -WhatIf no registra nada y devuelve el plan' {
        $plan = Register-PortalRegeneration -ContentPath $script:Content -OutputPath $script:Output -WhatIf
        Should -Invoke -ModuleName IsoPortal Invoke-TaskRegistration -Times 0 -Exactly
        $plan.TaskName | Should -Be 'IsoPortal-Regenerar'
        $plan.IntervalMinutes | Should -Be 30
        $plan.Execute | Should -Be 'powershell.exe'
        $plan.Arguments | Should -Match 'New-CompliancePortal'
        $plan.Arguments | Should -Match ([regex]::Escape('ipg-no-existe-salida.html'))
        $plan.WeekdaysOnly | Should -BeTrue
    }
    It '-WhatIf tampoco retira tareas con -Unregister' {
        Register-PortalRegeneration -ContentPath $script:Content -OutputPath $script:Output -Unregister -WhatIf | Out-Null
        Should -Invoke -ModuleName IsoPortal Invoke-TaskRegistration -Times 0 -Exactly
    }
    It 'sin -WhatIf llama una sola vez al registrador (mock) con el plan elegido' {
        $plan = Register-PortalRegeneration -ContentPath $script:Content -OutputPath $script:Output -TaskName 'Prueba-Portal' -IntervalMinutes 15 -StartTime '08:30' -IncludeWeekends -Confirm:$false
        Should -Invoke -ModuleName IsoPortal Invoke-TaskRegistration -Times 1 -Exactly -ParameterFilter { $Plan.TaskName -eq 'Prueba-Portal' -and $Plan.IntervalMinutes -eq 15 -and $Plan.StartTime -eq '08:30' -and -not $Plan.WeekdaysOnly }
        $plan.Description | Should -Match 'todos los días'
    }
    It '-Unregister llama al registrador en modo retiro' {
        Register-PortalRegeneration -ContentPath $script:Content -OutputPath $script:Output -Unregister -Confirm:$false | Out-Null
        Should -Invoke -ModuleName IsoPortal Invoke-TaskRegistration -Times 1 -Exactly -ParameterFilter { $Remove }
    }
    It 'escapa las comillas simples de las rutas en el comando de la tarea' {
        $plan = Register-PortalRegeneration -ContentPath "C:\datos\O'Brien" -OutputPath 'C:\salida\portal.html' -WhatIf
        $plan.Arguments | Should -Match "O''Brien"
    }
    It 'valida el intervalo' {
        { Register-PortalRegeneration -ContentPath $script:Content -OutputPath $script:Output -IntervalMinutes 1 -WhatIf } | Should -Throw
    }
}

Describe 'Seguridad de las pruebas del programador' {
    It 'no existe ninguna tarea de prueba registrada en el sistema' {
        if (Get-Command Get-ScheduledTask -ErrorAction SilentlyContinue) {
            @(Get-ScheduledTask -TaskName 'Prueba-Portal', 'IsoPortal-Regenerar' -ErrorAction SilentlyContinue).Count | Should -Be 0
        } else { Set-ItResult -Skipped -Because 'Get-ScheduledTask solo existe en Windows' }
    }
}
