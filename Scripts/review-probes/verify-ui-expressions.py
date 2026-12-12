#!/usr/bin/env python3
"""Run from a clean, UI-patched Guitar Toolkit checkout with Swift 6 on PATH.
This is not a SwiftUI type check. The probe tests extracted pure expressions.
"""
import shutil
from pathlib import Path
import tempfile,subprocess,math,os,re,json,runpy
root=Path.cwd()
ui=root/'Sources/GuitarTunerUI'
mac=root/'Sources/GuitarTunerMac'
kit=root/'Sources/GuitarTunerKit'
tool = shutil.which('swiftc')
if not tool:
    raise SystemExit('Swift 6 compiler not found on PATH. Install Swift 6 or Xcode first.')
if not __debug__:
    raise SystemExit('Do not run this verification with Python optimisation enabled.')
def read(name):
    return (ui/(name+'.swift')).read_text()
def block(source,start,end):
    a=source.index(start)
    return source[a:source.index(end,a+len(start))]
def lines(source,*orders):
    return '\n'.join(next(l.strip() for l in source.splitlines() if l.strip().startswith(prefix)) for prefix in orders)
picker=read('StringPickerView')
board=read('FretboardView')
journal=read('LearningView')
compact=(mac/'CompactTunerView.swift').read_text()
gauge=read('TunerGaugeView')
keys=runpy.run_path('Scripts/check-localizations.py')['read_strings']
en=keys(ui/'Resources/en.lproj/Localizable.strings'); zh=keys(ui/'Resources/zh-Hans.lproj/Localizable.strings')
assert len(en)==len(zh) and en.keys()==zh.keys()
rawScales=re.findall(r'= "([^"]+)"',(kit/'Scales/Scale.swift').read_text().split('public var id')[0])
assert len(rawScales)==17 and set(rawScales).issubset(en)
assert 'controller.reading' not in compact.split('private struct CompactPitchReadout')[0]
assert read('TunerView').count('LiveStringPicker(controller: controller)')==2
assert read('TunerView').count('capoFret: controller.capoFret,')==1
assert read('TunerControlsView').count('preset.strings(capoFret: controller.capoFret)')==1
assert 'spokenLabel:' in picker and 'action: { onSelect(.locked(string.id)) }' in picker
assert read('ChordPracticeView').count('            chordShortcuts\n')==2
assert read('ChordPracticeView').count('quick.toggleFavorite(chord: chordChoice)')==1
assert 'revealsName ?' in read('ChordDiagramView') and 'guard revealsName else { return }' in read('ChordDiagramView')
assert read('TuningLibraryView').count('= filteredGroups')==1
assert 'Text(ToolkitStrings.text("Listening…"))' in read('PitchChallengeView') and '.accessibilityHidden(playback == nil)' in read('PitchChallengeView')
assert 'isPresented: $confirmsClearHistory' in read('SettingsView')
subst = {x: zh[x] for x in ['Open chords','No capo','Capo %@','Library chords','String %@ · %@ · %@ Hz','String %@, fret %@, %@, degree %@']}
preamble='import Foundation\n' + '''
enum ToolkitStrings {
    static let strings: [String:String] = ['''+',\n'.join(json.dumps(k,ensure_ascii=False)+':'+json.dumps(v,ensure_ascii=False) for k,v in subst.items())+''']
    static func text(_ key:String) -> String { strings[key] ?? key }
    static func format(_ key:String,_ args:CVarArg...) -> String { String(format: text(key),locale: Locale(identifier:"zh_Hans_CN"),arguments:args) }
}
'''
# Exercise the exact presentation expressions without stubbing any audio or SwiftUI.
code=preamble+'\nstruct UIProbe {\n' + block(journal,'    private func gameTitle','    private func total').replace('private func','func')+'\n'+block(board,'    private func positionLabel','    private var board').replace('private func','func')+'\n'
for mobile in [True,False]:
    fn=block(board,'    private func fretWidth','    private var tuningLabel')
    fn=fn.replace('private func fretWidth(_ fret: Int)',f'func width{"Mobile" if mobile else "Desktop"}(_ fret: Int, upperFrets: Bool)').replace('#if os(iOS)', '#if true' if mobile else '#if false')
    code+='\n'+fn
code+='''}
let p=UIProbe()
var n=0
for preset in TuningPreset.all {
    for capoFret in 0...12 {
        for referencePitch in [415.0,440.0,466.0] {
            '''+lines(picker,'let targets = preset.strings(')+'''
            precondition(targets.count == preset.strings.count)
            for leftHanded in [false,true] {
                let ordered = leftHanded ? Array(targets.reversed()) : targets
                var visual=Set<String>()
                for string in ordered {
                    '''+lines(picker,'let number =','let repeated =','let hertz =')+'''
                    let title = '''+block(picker,'chip(title: repeated ? ', ',\n                 subtitle:').replace('chip(title: ','')+'''
                    let spoken = '''+block(picker,'spokenLabel: ToolkitStrings.format(', ',\n                 action:').replace('spokenLabel: ','')+'''
                    precondition(visual.insert(title).inserted)
                    precondition(string.midiNumber == preset.strings[string.id].midiNumber + capoFret)
                    precondition(spoken.contains(number) && spoken.contains(string.noteName) && spoken.contains(hertz))
                    precondition(ordered.firstIndex(where:{$0.id==string.id}) == (leftHanded ? targets.count-1-string.id : string.id))
                    if preset == .standardGuitar && capoFret == 2 && string.id == 0 && referencePitch == 440 && !leftHanded {
                        precondition(string.noteName=="F♯2" && abs(string.frequency()-92.4986)<0.0001)
                        print("capo 2 / low E:",title,hertz,spoken)
                    }
                    n+=1
                }
            }
        }
    }
}
print("target presentations:",n,"across",TuningPreset.all.count,"presets")
for fret in 0...24 {
    let m = p.widthMobile(fret,upperFrets:fret>12)
    let d = p.widthDesktop(fret,upperFrets:fret>12)
    let old:CGFloat = fret==0 ? 44 : (fret>12 ? 96 : 48)*pow(2.0,-CGFloat(fret-1)/12.0)
    precondition(m >= 44 && abs(d-old)<0.000001)
    if fret == 12 || fret == 24 { print("fret",fret,"mobile",m,"desktop",d) }
}
let label=p.positionLabel(0,5,Note(midiNumber:69),0)
precondition(label.contains("第 1 弦") && label.contains("第 5 品") && label.contains("A4"))
print("position:",label)
func sample(_ key:String,game:GameHistoryEntry.Game = .timeAttack) -> String {
    p.gameTitle(GameHistoryEntry(game:game,configuration:key,correct:2,total:3))
}
let a=sample("Open chords/30/0/40/45/50/55/59/64")
let b=sample("All playable chords/120/2/40/45/50/55/59/64")
precondition(a.contains("开放和弦") && a.contains("无变调夹") && a.contains("E2 A2 D3 G3 B3 E4"))
precondition(b.contains("和弦库题组") && b.contains("变调夹") && b.contains("120"))
print("time attack:",a,"|",b)
for key in ["legacy", "Open chords/30/0/40/xx", "Open chords/0/2/40", "Open chords/30/-1/39","Open chords/30/0/99999","Open chords//0/40", "/30/0/40"] {
    precondition(sample(key)==key)
}
for entry in [GameHistoryEntry(game:.pitch,configuration:"test",correct:8,total:20,skipped:2), GameHistoryEntry(game:.timeAttack,configuration:"test",correct:8,total:20,skipped:2)] {
    '''+lines(journal,'let denominator = entry.game')+'''
    precondition(denominator == (entry.game == .pitch ? 18 : 20))
}
for reading in [TunerReading.idle,TunerReading(frequency:220,note:Note(midiNumber:57)),TunerReading(frequency:220,note:Note(midiNumber:57),cents:0,isInTune:true),TunerReading(frequency:220,note:Note(midiNumber:57),cents:-4,isHeld:true)] {
    for running in [false,true] {
        '''+block(compact,'        let live = controller.isRunning','        VStack(spacing: 4)').replace('controller.isRunning','running')+'''
        if !running || reading.isHeld || !reading.isSignalPresent { precondition(!live && cents == nil) }
        if live && cents != nil { precondition(direction=="In tune") }
        if live && cents == nil { precondition(direction=="No matching target") }
    }
}
print("journal, compact and fret checks: PASS")
'''
with tempfile.TemporaryDirectory(prefix="guitar-ui-checks-") as d:
    d=Path(d)
    (d/'main.swift').write_text(code)
    files=[kit/x for x in ['Analysis/NoteMath.swift','Analysis/TuningPreset.swift','Analysis/TuningPreset+Capo.swift','Analysis/TunerReading.swift','Practice/PracticeReview.swift','Scales/Scale.swift']]
    env=os.environ.copy();env['TMPDIR']=str(d);env['SWIFT_MODULECACHE_PATH']=str(d/'mods');env['CLANG_MODULE_CACHE_PATH']=str(d/'mods')
    subprocess.run([str(tool),'-swift-version','6','-module-cache-path',str(d/'mods'),*[str(x) for x in files],str(d/'main.swift'),'-o',str(d/'probe')],check=True,env=env,cwd=d)
    subprocess.run([str(d/'probe')],check=True,env=env,cwd=d)
def luminance(v): return v/12.92 if v<=0.04045 else ((v+0.055)/1.055)**2.4
def ratio(a,b): return (luminance(max(a,b))+.05)/(luminance(min(a,b))+.05)
print('sRGB estimates for root text: dark before %.2f:1, dark after %.2f:1, light after %.2f:1'%(ratio(.14,.08),ratio(.85,.08),ratio(.18,1)))
print("All 17 scale names found in both languages. Wiring and isolated presentation checks: PASS")
