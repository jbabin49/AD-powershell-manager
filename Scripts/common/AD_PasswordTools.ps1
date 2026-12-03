<#
.SYNOPSIS
    Fonctions communes de génération de mots de passe pour les scripts Active Directory.
.DESCRIPTION
    Ce fichier est destiné à être importé par dot-sourcing depuis les scripts du dépôt :
        . (Join-Path -Path $PSScriptRoot -ChildPath "..\common\AD_PasswordTools.ps1")

    Il expose New-ADSecurePassword, qui génère un mot de passe aléatoire à partir de
    System.Security.Cryptography.RandomNumberGenerator (générateur cryptographique).

    Get-Random n'est volontairement pas utilisé : il repose sur System.Random, qui est
    un générateur pseudo-aléatoire non cryptographique, prédictible à partir de sa graine.
    Get-SecureRandom n'est pas utilisé non plus car il n'existe qu'à partir de
    PowerShell 7.4 et ce dépôt doit rester compatible Windows PowerShell 5.1.
.NOTES
    Auteur: Julien Babin
    Version: 1.0
    Compatibilité: Windows PowerShell 5.1 et versions ultérieures
#>

Function Get-ADSecureRandomIndex {
    <#
    .SYNOPSIS
        Retourne un entier aléatoire cryptographique dans l'intervalle [0, MaximumValue).
    .DESCRIPTION
        Utilise un tirage de 4 octets avec rejet des valeurs hors plage (rejection sampling)
        afin d'éviter le biais modulo : un simple "valeur % MaximumValue" rendrait les
        premiers indices plus probables que les derniers lorsque 2^32 n'est pas un
        multiple de MaximumValue.
    .PARAMETER MaximumValue
        Borne supérieure exclue. Doit être strictement positive.
    .PARAMETER Rng
        Instance de RandomNumberGenerator à utiliser pour le tirage.
    #>
    param (
        [Parameter(Mandatory = $true)]
        [int]$MaximumValue,
        [Parameter(Mandatory = $true)]
        [System.Security.Cryptography.RandomNumberGenerator]$Rng
    )

    if ($MaximumValue -le 0) {
        throw "Erreur: MaximumValue doit être strictement positif."
    }

    # Plus grand multiple de MaximumValue contenu dans l'espace des UInt32 (2^32 valeurs).
    $space = [uint64]4294967296
    $limit = $space - ($space % [uint64]$MaximumValue)

    $buffer = New-Object byte[] 4
    do {
        $Rng.GetBytes($buffer)
        $value = [uint64][System.BitConverter]::ToUInt32($buffer, 0)
    } while ($value -ge $limit)

    return [int]($value % [uint64]$MaximumValue)
}

Function New-ADSecurePassword {
    <#
    .SYNOPSIS
        Génère un mot de passe aléatoire cryptographiquement sûr.
    .DESCRIPTION
        Le mot de passe contient au moins une majuscule, une minuscule, un chiffre et un
        caractère spécial, afin de satisfaire les stratégies de complexité Active Directory.
        Les caractères sont ensuite mélangés par un battage de Fisher-Yates alimenté par le
        même générateur cryptographique, de sorte que la position des classes de caractères
        ne soit pas devinable.

        La valeur retournée est une chaîne en clair : elle ne doit jamais être écrite dans un
        journal. L'appelant la convertit en SecureString pour les cmdlets Active Directory et
        ne l'affiche qu'une seule fois, pour transmission à l'utilisateur.
    .PARAMETER Length
        Longueur du mot de passe. 16 par défaut, minimum 8 (4 classes de caractères garanties).
    .EXAMPLE
        $plain = New-ADSecurePassword -Length 16
        $secure = ConvertTo-SecureString -String $plain -AsPlainText -Force
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '',
        Justification = "La fonction ne modifie aucun état : elle calcule et retourne une valeur.")]
    param (
        [int]$Length = 16
    )

    if ($Length -lt 8) {
        throw "Erreur: La longueur du mot de passe doit être d'au moins 8 caractères."
    }

    $uppercase = [char[]]'ABCDEFGHIJKLMNOPQRSTUVWXYZ'
    $lowercase = [char[]]'abcdefghijklmnopqrstuvwxyz'
    $numbers   = [char[]]'0123456789'
    $special   = [char[]]'!@#$%&*+=?'
    $allChars  = $uppercase + $lowercase + $numbers + $special

    $rng = [System.Security.Cryptography.RandomNumberGenerator]::Create()
    try {
        $password = New-Object System.Collections.Generic.List[char]

        # Garantir au moins un caractère de chaque classe.
        foreach ($set in @($uppercase, $lowercase, $numbers, $special)) {
            $password.Add($set[(Get-ADSecureRandomIndex -MaximumValue $set.Length -Rng $rng)])
        }

        # Compléter la longueur demandée sur l'ensemble du jeu de caractères.
        for ($i = $password.Count; $i -lt $Length; $i++) {
            $password.Add($allChars[(Get-ADSecureRandomIndex -MaximumValue $allChars.Length -Rng $rng)])
        }

        # Battage de Fisher-Yates : chaque permutation est équiprobable.
        for ($i = $password.Count - 1; $i -gt 0; $i--) {
            $j = Get-ADSecureRandomIndex -MaximumValue ($i + 1) -Rng $rng
            $swap = $password[$i]
            $password[$i] = $password[$j]
            $password[$j] = $swap
        }

        return (-join $password)
    } finally {
        $rng.Dispose()
    }
}
