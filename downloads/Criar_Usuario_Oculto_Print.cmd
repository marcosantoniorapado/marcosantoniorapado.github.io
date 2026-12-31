@echo off
setlocal
set "NG_PRINT_SOURCE=%~f0"
powershell.exe -NoProfile -STA -Command "$ErrorActionPreference='Stop'; try { $s=[IO.File]::ReadAllText($env:NG_PRINT_SOURCE); $m=':: ---PS1---'; $i=$s.IndexOf([char]10+$m); if($i -lt 0){throw 'Marcador ausente'}; & ([scriptblock]::Create($s.Substring($i+1+$m.Length))) } catch { Write-Host $_; exit 1 }"
if errorlevel 1 pause
exit /b
:: ---PS1---
$ErrorActionPreference='Stop'
try {
Add-Type -AssemblyName PresentationFramework,PresentationCore,WindowsBase
$admin=[Security.Principal.WindowsPrincipal]::new([Security.Principal.WindowsIdentity]::GetCurrent())
if (-not $admin.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    try {
        $command='$env:NG_PRINT_SOURCE = '+"'"+$env:NG_PRINT_SOURCE.Replace("'","''")+"'; "+'$s=[IO.File]::ReadAllText($env:NG_PRINT_SOURCE); $m=":: ---PS1---"; & ([scriptblock]::Create($s.Substring($s.IndexOf([char]10+$m)+1+$m.Length)))'
        $encoded=[Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($command))
        Start-Process -FilePath powershell.exe -Verb RunAs -WindowStyle Hidden -ArgumentList "-NoProfile -STA -WindowStyle Hidden -EncodedCommand $encoded"
    } catch { [void][System.Windows.MessageBox]::Show('Autorização administrativa cancelada ou indisponível.') }
    return
}
[xml]$xaml=@'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml" Title="NG Master — Gerenciador de usuários" Width="550" SizeToContent="Height" ResizeMode="NoResize" WindowStartupLocation="CenterScreen" Background="#F5F7FA" FontFamily="Segoe UI" FontSize="14">
<Window.Resources>
<Style TargetType="TextBox"><Setter Property="Padding" Value="9"/><Setter Property="Margin" Value="0,5,0,12"/><Setter Property="BorderBrush" Value="#CBD5E1"/></Style>
<Style TargetType="PasswordBox"><Setter Property="Padding" Value="9"/><Setter Property="Margin" Value="0,5,0,12"/><Setter Property="BorderBrush" Value="#CBD5E1"/></Style>
<Style TargetType="Button"><Setter Property="Padding" Value="16,9"/><Setter Property="Margin" Value="5,0,0,0"/><Setter Property="Cursor" Value="Hand"/></Style>
</Window.Resources>
<StackPanel Margin="26">
<TextBlock Text="Configuração de usuário local" FontSize="23" FontWeight="SemiBold" Foreground="#172033"/>
<TextBlock Text="Compartilhamento de impressoras e recursos na rede." Margin="0,6,0,22" Foreground="#526174" TextWrapping="Wrap"/>
<TextBlock Text="Nome do usuário"/><TextBox x:Name="UserName" Text="Print"/>
<TextBlock Text="Senha"/><PasswordBox x:Name="Pass"/><TextBox x:Name="PassVisible" Visibility="Collapsed"/>
<TextBlock Text="Confirmar senha"/><PasswordBox x:Name="Confirm"/><TextBox x:Name="ConfirmVisible" Visibility="Collapsed"/>
<CheckBox x:Name="ShowPassword" Content="Mostrar senha" Margin="0,0,0,14"/>
<Button x:Name="Generate" Content="Gerar senha aleatória" HorizontalAlignment="Left" Margin="0,0,0,12"/>
<TextBlock Text="Senha de livre escolha, respeitando as políticas do Windows." TextWrapping="Wrap" Foreground="#526174"/>
<Border Background="#E8EEF5" CornerRadius="6" Padding="12" Margin="0,18,0,18">
  <StackPanel>
    <CheckBox x:Name="HideAccount" Content="Conta oculta na tela de logon" IsChecked="True" Margin="0,0,0,6"/>
    <TextBlock x:Name="AccountInfo" Text="Conta comum, oculta, sem privilégios administrativos e com senha que não expira." TextWrapping="Wrap" Foreground="#334155"/>
  </StackPanel>
</Border>
<StackPanel Orientation="Horizontal" HorizontalAlignment="Right"><Button x:Name="Cancel" Content="Cancelar" IsCancel="True"/><Button x:Name="Create" Content="Avançar" IsDefault="True" Background="#0067C0" Foreground="White" BorderBrush="#0067C0"/></StackPanel>
</StackPanel></Window>
'@
$reader = New-Object System.Xml.XmlNodeReader -ArgumentList $xaml
$w = [System.Windows.Markup.XamlReader]::Load($reader)
foreach($n in 'UserName','Pass','PassVisible','Confirm','ConfirmVisible','ShowPassword','Generate','HideAccount','AccountInfo','Cancel','Create'){Set-Variable -Name $n -Value $w.FindName($n)}

$UpdateAccountInfo = {
    if ($HideAccount.IsChecked) {
        $AccountInfo.Text = 'Conta comum, oculta, sem privilégios administrativos e com senha que não expira.'
    } else {
        $AccountInfo.Text = 'Conta comum, visível, sem privilégios administrativos e com senha que não expira.'
    }
}
$HideAccount.Add_Checked($UpdateAccountInfo)
$HideAccount.Add_Unchecked($UpdateAccountInfo)
& $UpdateAccountInfo

$ShowPassword.Add_Checked({$PassVisible.Text=$Pass.Password;$ConfirmVisible.Text=$Confirm.Password;$Pass.Visibility='Collapsed';$Confirm.Visibility='Collapsed';$PassVisible.Visibility='Visible';$ConfirmVisible.Visibility='Visible'})
$ShowPassword.Add_Unchecked({$Pass.Password=$PassVisible.Text;$Confirm.Password=$ConfirmVisible.Text;$PassVisible.Clear();$ConfirmVisible.Clear();$PassVisible.Visibility='Collapsed';$ConfirmVisible.Visibility='Collapsed';$Pass.Visibility='Visible';$Confirm.Visibility='Visible'})
$Generate.Add_Click({$rng=[Security.Cryptography.RandomNumberGenerator]::Create();try{$b=New-Object byte[] 18;$rng.GetBytes($b);$p='Aa1!'+[Convert]::ToBase64String($b);$Pass.Password=$p;$Confirm.Password=$p;$PassVisible.Text=$p;$ConfirmVisible.Text=$p}finally{$rng.Dispose()}})
$Cancel.Add_Click({$w.Close()})
$Create.Add_Click({
    $name=$UserName.Text.Trim()
    if($ShowPassword.IsChecked){$p=$PassVisible.Text;$q=$ConfirmVisible.Text}else{$p=$Pass.Password;$q=$Confirm.Password}
    if(!$name -or !$p){[void][System.Windows.MessageBox]::Show('Informe o nome e a senha.');return}
    if($p -cne $q){[void][System.Windows.MessageBox]::Show('As senhas devem coincidir.');return}
    try {
        if(Get-LocalUser | Where-Object {$_.Name -eq $name}){throw 'Essa conta já existe. Nenhuma alteração foi feita.'}
        $secure=ConvertTo-SecureString $p -AsPlainText -Force
        $account=New-LocalUser -Name $name -Password $secure -Description 'Conta para compartilhamento de recursos' -PasswordNeverExpires -ErrorAction Stop
        try {Add-LocalGroupMember -SID 'S-1-5-32-545' -Member $account -ErrorAction Stop} catch {Remove-LocalUser -SID $account.SID -ErrorAction Stop;throw}

        $userListPath = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Winlogon\SpecialAccounts\UserList'
        if (-not (Test-Path $userListPath)) {
            New-Item -Path $userListPath -Force | Out-Null
        }
        if ($HideAccount.IsChecked) {
            New-ItemProperty -Path $userListPath -Name $name -PropertyType DWord -Value 0 -Force | Out-Null
            $modo = 'oculta'
        } else {
            Remove-ItemProperty -Path $userListPath -Name $name -ErrorAction SilentlyContinue
            $modo = 'visível'
        }

        [void][System.Windows.MessageBox]::Show("Conta $name criada ($modo, senha sem expiração). Configure as permissões da impressora separadamente.",'NG Master')
        $w.Close()
    }catch{[void][System.Windows.MessageBox]::Show($_.Exception.Message,'Erro')}
})
[void]$w.ShowDialog()
$Pass.Clear();$Confirm.Clear();$PassVisible.Clear();$ConfirmVisible.Clear()

} catch {
    $message = $_.Exception.Message + [Environment]::NewLine + $_.ScriptStackTrace
    try {
        Add-Type -AssemblyName System.Windows.Forms
        [void][System.Windows.Forms.MessageBox]::Show($message, 'NG Master - Erro de inicializacao')
    } catch {
        Write-Host $message
        Read-Host 'Pressione Enter para fechar'
    }
    exit 1
}