<#
    Configuration PSScriptAnalyzer du dépôt.

    Les scripts de ce dépôt doivent rester exécutables par Windows PowerShell 5.1,
    la version livrée avec Windows Server, sans dépendre de PowerShell 7.

    Les trois règles de compatibilité ci-dessous ne sont pas actives par défaut : elles
    doivent être configurées explicitement avec les versions ou profils visés. Elles
    signalent la syntaxe, les commandes et les types .NET absents de la cible — par
    exemple Get-SecureRandom (PowerShell 7.4+), l'opérateur ternaire ? : ou les
    méthodes statiques de RandomNumberGenerator propres à .NET Core.

    Utilisation :
        Invoke-ScriptAnalyzer -Path .\Scripts -Recurse -Settings .\PSScriptAnalyzerSettings.psd1
#>
@{
    IncludeDefaultRules = $true

    Rules = @{
        PSUseCompatibleSyntax = @{
            Enable         = $true
            TargetVersions = @('5.1')
        }

        # Windows Server 2019 et Windows Server 2016, Windows PowerShell 5.1 sur .NET Framework
        PSUseCompatibleCommands = @{
            Enable         = $true
            TargetProfiles = @(
                'win-48_x64_10.0.17763.0_5.1.17763.316_x64_4.0.30319.42000_framework',
                'win-8_x64_10.0.14393.0_5.1.14393.2791_x64_4.0.30319.42000_framework'
            )
        }

        PSUseCompatibleTypes = @{
            Enable         = $true
            TargetProfiles = @(
                'win-48_x64_10.0.17763.0_5.1.17763.316_x64_4.0.30319.42000_framework',
                'win-8_x64_10.0.14393.0_5.1.14393.2791_x64_4.0.30319.42000_framework'
            )
        }
    }
}
