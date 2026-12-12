#!/usr/bin/env python3
"""Generate a complete, native-architecture WiX 5 MSI payload."""
import argparse
import hashlib
import re
import uuid
import xml.etree.ElementTree as ET
from pathlib import Path

NS='http://wixtoolset.org/schemas/v4/wxs'
ET.register_namespace('',NS)
NAMESPACE=uuid.UUID('2cc426f3-d3b3-4c29-8752-78dc5ba5a00a')
FULL_UI = 'UILevel = 5'
FULL_INSTALL_UI = f'{FULL_UI} AND NOT Installed AND NOT REMOVE AND NOT REINSTALL AND NOT PATCH'


def add(parent,tag,**attrs):return ET.SubElement(parent,'{'+NS+'}'+tag,attrs)
def identifier(prefix,value):return prefix+hashlib.sha256(value.encode()).hexdigest()[:24]


def add_complete_dialog(ui, dialog_id, text):
    dialog = add(ui, "Dialog", Id=dialog_id, Width="320", Height="136", Title="[ProductName]")
    add(dialog, "Control", Id="CompleteText", Type="Text", X="18", Y="20", Width="284", Height="28", Text=text)
    return dialog


def add_finish_button(dialog):
    return add(dialog, "Control", Id="Finish", Type="PushButton", X="244", Y="104", Width="60", Height="18",
               Default="yes", Text="Terminer")


def add_finish_launch(package):
    # Type 34 uses the installed directory as the working directory. The
    # immediate UI event starts the exact installed file under the current user.
    action = "LaunchTramSimApplication"
    add(package, "CustomAction", Id=action, Directory="INSTALLDIR",
        ExeCommand='"[#TramSimExe]"', Execute="immediate", Impersonate="yes", Return="asyncNoWait")
    add(package, "UIRef", Id="WixUI_Common")
    add(package, "UIRef", Id="WixUI_ErrorProgressText")
    ui = add(package, "UI")
    for font, size in (("WixUI_Font_Normal", "8"), ("WixUI_Font_Bigger", "12"), ("WixUI_Font_Title", "9")):
        add(ui, "TextStyle", Id=font, FaceName="Tahoma", Size=size)
    add(ui, "Property", Id="DefaultUIFont", Value="WixUI_Font_Normal")
    for dialog_ref in ("ErrorDlg", "FatalError", "FilesInUse", "MsiRMFilesInUse", "PrepareDlg", "ProgressDlg",
                       "ResumeDlg", "UserExit"):
        add(ui, "DialogRef", Id=dialog_ref)

    dialog_id = "TramSimInstallComplete"
    dialog = add_complete_dialog(ui, dialog_id, "Opération terminée.")
    choice = "TramSimLaunchGame"
    # An unset private property keeps the checkbox off and out of the command line.
    add(dialog, "Control", Id="LaunchGame", Type="CheckBox", X="18", Y="64", Width="284", Height="18",
        Property=choice, CheckBoxValue="1", Hidden="yes", ShowCondition=FULL_INSTALL_UI, Text="Lancer Tram Sim France")
    finish = add_finish_button(dialog)
    add(finish, "Publish", Event="DoAction", Value=action, Order="1",
        Condition=f"{FULL_INSTALL_UI} AND {choice} = 1")
    add(finish, "Publish", Event="EndDialog", Value="Return", Order="2")
    add(add(ui, "InstallUISequence"), "Show", Dialog=dialog_id, OnExit="success", Condition=FULL_UI)

    # An administrative extraction has its own completion dialog and no launch event.
    admin_id = "TramSimAdminComplete"
    admin = add_complete_dialog(ui, admin_id, "Extraction administrative terminée.")
    add(add_finish_button(admin), "Publish", Event="EndDialog", Value="Return")
    add(add(ui, "AdminUISequence"), "Show", Dialog=admin_id, OnExit="success", Condition=FULL_UI)


def generate(source,arch,version, *, launch_on_finish=False):
    if arch not in ('x64','arm64'):raise ValueError('Native x64 or arm64 architecture required')
    if not re.fullmatch(r'\d+\.\d+\.\d+',version):raise ValueError('MSI version must be major.minor.patch')
    major,minor,build=map(int,version.split('.'))
    if major>255 or minor>255 or build>65535:raise ValueError('Version exceeds MSI limits')
    source=source.resolve()
    files=sorted(p for p in source.rglob('*') if p.is_file())
    for path in files:
        if path.is_symlink() or not path.resolve().is_relative_to(source):raise ValueError('Unsafe payload path')
    names={p.relative_to(source).as_posix().lower() for p in files}
    if not {'tramsimfrance.exe','tramsimfrance.pck'}<=names:raise ValueError('Missing game executable or data pack')
    root=ET.Element('{'+NS+'}Wix')
    package=add(root,'Package',Name='Tram Sim France ('+arch.upper()+')',Manufacturer='Tram Sim France',
                Version=version,Language='1036',Scope='perUser',InstallerVersion='500',
                UpgradeCode=str(uuid.uuid5(NAMESPACE,'upgrade/'+arch)).upper())
    add(package,'MajorUpgrade',AllowSameVersionUpgrades='yes',Schedule='afterInstallInitialize',
        DowngradeErrorMessage='Une version plus récente de Tram Sim France est déjà installée.')
    add(package,'MediaTemplate',EmbedCab='yes',CompressionLevel='medium')
    remembered=add(package,'Property',Id='INSTALLDIR',Secure='yes')
    add(remembered,'RegistrySearch',Id='RememberedInstallDirectory',Root='HKCU',
        Key='Software\\TramSimFrance\\'+arch,Name='InstallDir',Type='raw',Bitness='always64')
    local=add(package,'StandardDirectory',Id='LocalAppDataFolder')
    programs=add(local,'Directory',Id='UserPrograms',Name='Programs')
    product=add(programs,'Directory',Id='ProductRoot',Name='TramSimFrance')
    install=add(product,'Directory',Id='INSTALLDIR',Name=arch)
    directories={'':install};components=[]
    for path in files:
        relative=path.relative_to(source);parent=''
        for part in relative.parts[:-1]:
            current=(parent+'/' if parent else '')+part
            if current not in directories:directories[current]=add(directories[parent],'Directory',Id=identifier('D',current),Name=part)
            parent=current
        key=relative.as_posix();component_id=identifier('C',arch+'/'+key)
        component=add(directories[parent],'Component',Id=component_id,
                      Guid=str(uuid.uuid5(NAMESPACE,arch+'/'+key)).upper(),Bitness='always64')
        add(component,'File',Id='TramSimExe' if key.lower()=='tramsimfrance.exe' else identifier('F',key),
            Source=str(path),Name=relative.name)
        # Per-user profile components need HKCU key paths (MSI ICE38/ICE57).
        add(component,'RegistryValue',Root='HKCU',Key='Software\\TramSimFrance\\'+arch+'\\Files',
            Name=identifier('file_',key),Type='integer',Value='1',KeyPath='yes')
        components.append(component_id)
    menu=add(package,'StandardDirectory',Id='ProgramMenuFolder')
    appmenu=add(menu,'Directory',Id='AppMenu',Name='Tram Sim France')
    shortcuts=add(appmenu,'Component',Id='UserShortcuts',Guid=str(uuid.uuid5(NAMESPACE,arch+'/shortcuts')).upper(),Bitness='always64')
    add(shortcuts,'Shortcut',Id='StartShortcut',Name='Tram Sim France ('+arch.upper()+')',
        Target='[INSTALLDIR]TramSimFrance.exe',WorkingDirectory='INSTALLDIR')
    add(shortcuts,'RemoveFolder',Id='RemoveAppMenu',On='uninstall')
    for folder in [programs,product,*directories.values()]:
        add(shortcuts,'RemoveFolder',Id='Remove_'+folder.get('Id'),Directory=folder.get('Id'),On='uninstall')
    add(shortcuts,'RegistryValue',Root='HKCU',Key='Software\\TramSimFrance\\'+arch,Name='installed',Type='integer',Value='1',KeyPath='yes')
    # Registry-keyed per-user components cannot recover a custom target folder
    # from a file key path. Persist it for repair, upgrade and uninstall.
    add(shortcuts,'RegistryValue',Root='HKCU',Key='Software\\TramSimFrance\\'+arch,
        Name='InstallDir',Type='string',Value='[INSTALLDIR]')
    components.append('UserShortcuts')
    feature=add(package,'Feature',Id='Complete',Title='Tram Sim France',Level='1')
    for component in components:add(feature,'ComponentRef',Id=component)
    if launch_on_finish:
        add_finish_launch(package)
    ET.indent(root,space='  ')
    return ET.ElementTree(root)


if __name__=='__main__':
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('--source', type=Path, required=True)
    p.add_argument('--arch', choices=('x64', 'arm64'), required=True)
    p.add_argument('--version', required=True)
    p.add_argument('--output', type=Path, required=True)
    p.add_argument('--launch-on-finish', action='store_true',
                   help='Offer to launch the installed game after a successful interactive install (native WiX only)')
    args = p.parse_args()
    args.output.parent.mkdir(parents=True, exist_ok=True)
    generate(args.source, args.arch, args.version, launch_on_finish=args.launch_on_finish).write(
        args.output, encoding='utf-8', xml_declaration=True)
