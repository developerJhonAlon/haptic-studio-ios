import React, { useEffect, useRef, useState } from 'react';
import { Alert, AppState, ActivityIndicator, Platform, Pressable, ScrollView, StyleSheet, Switch, Text, View } from 'react-native';
import { SafeAreaProvider, SafeAreaView } from 'react-native-safe-area-context';
import * as DocumentPicker from 'expo-document-picker';
import { File } from 'expo-file-system';
import * as Haptics from 'expo-haptics';
import { useKeepAwake } from 'expo-keep-awake';
import { requireOptionalNativeModule } from 'expo-modules-core';
import { VideoView, useVideoPlayer } from 'expo-video';
import { effectNames, parseProject, pulseWindow, previewPulses, formatTime } from './src/project.mjs';

const native = Platform.OS === 'ios' ? requireOptionalNativeModule('HapticMovie') : null;
const demo = Object.keys(effectNames).map((type,i) => ({id:`demo-${i}`,type,start:0,duration:type==='tap' ? 0.15 : type==='heartbeat' ? 0.7 : 1.2,intensity:75,sharpness:50}));
function Button({title,onPress,disabled,secondary}) { return <Pressable accessibilityRole="button" onPress={onPress} disabled={disabled} style={[s.button,secondary && s.secondary,disabled && {opacity:0.4}]}><Text style={[s.buttonText,secondary && {color:'#dcE8d3'}]}>{title}</Text></Pressable>; }
export default function App() { return <SafeAreaProvider><Studio /></SafeAreaProvider>; }
function Studio() {
  const [project,setProject]=useState(null), [asset,setAsset]=useState(null), [busy,setBusy]=useState(false), [enabled,setEnabled]=useState(true), [time,setTime]=useState(0), [playing,setPlaying]=useState(false), [available,setAvailable]=useState(false);
  const [active,setActive]=useState(''), [playerError,setPlayerError]=useState('');
  const projectRef=useRef(null), enabledRef=useRef(true), lastTime=useRef(-0.001), playingRef=useRef(false), seekingUntil=useRef(0), timers=useRef([]);
  const player=useVideoPlayer(asset?.uri ?? null,p => {p.timeUpdateEventInterval=0.03;});
  useKeepAwake();
  function clearDemo() { timers.current.forEach(clearTimeout); timers.current=[]; }
  const impact = value => Haptics.impactAsync(value>70 ? Haptics.ImpactFeedbackStyle.Heavy : value>35 ? Haptics.ImpactFeedbackStyle.Medium : Haptics.ImpactFeedbackStyle.Light).catch(() => {});
  useEffect(() => { if(native) native.isSupported().then(setAvailable).catch(() => setAvailable(false)); },[]);
  useEffect(() => {projectRef.current=project;},[project]);
  useEffect(() => {enabledRef.current=enabled; if(!enabled) clearDemo();},[enabled]);
  useEffect(() => {
    const a=player.addListener('playingChange',e => {playingRef.current=e.isPlaying;setPlaying(e.isPlaying);if(!e.isPlaying) {lastTime.current=player.currentTime-0.001;setActive('');}});
    const b=player.addListener('timeUpdate',e => {
      const t=e.currentTime; setTime(t);
      const p=projectRef.current;
      if(playingRef.current && enabledRef.current && p && Date.now()>seekingUntil.current) {
        const pulses=pulseWindow(p.effects,lastTime.current,t);
        // A delayed JS tick must not fire a burst of old impacts.
        if(pulses.length) impact(Math.max(...pulses.map(x => x.intensity)));
        const e=p.effects.find(x => x.start<=t && t<x.start+x.duration); setActive(e ? effectNames[e.type] : '');
      }
      lastTime.current=t;
    });
    const c=player.addListener('statusChange',e => {if(e.status==='error') {setPlayerError('Este video no se puede reproducir. Usa el mismo archivo en MP4/H.264.');player.pause();}});
    const d=AppState.addEventListener('change',state => {if(state!=='active') {player.pause(); clearDemo();}});
    return () => {a.remove();b.remove();c.remove();d.remove();clearDemo();};
  },[player]);
  async function pickProject() {
    player.pause();clearDemo();setBusy(true);
    try {
      const result=await DocumentPicker.getDocumentAsync({type:'*/*',copyToCacheDirectory:true});
      if(result.canceled) return;
      const a=result.assets[0], file=new File(a.uri); if(a.size>5_000_000 || file.size>5_000_000) throw new Error('El proyecto supera 5 MB.');
      const p=parseProject(await file.text()); setProject(p);projectRef.current=p;setAsset(null);setTime(0);lastTime.current=-0.001;setPlayerError('');
    } catch(e) {Alert.alert('No se pudo abrir el proyecto',e.message);} finally {setBusy(false);}
  }
  async function pickVideo() {
    player.pause();clearDemo();setBusy(true);
    try {
      const result=await DocumentPicker.getDocumentAsync({type:'video/*',copyToCacheDirectory:true}); if(result.canceled) return;
      const a=result.assets[0];
      const accept=() => {setAsset(a);setTime(0);lastTime.current=-0.001;setPlayerError('');};
      if(a.name!==project.video.name) Alert.alert('Comprueba el video',`El proyecto usa «${project.video.name}». Seleccionaste «${a.name}». Una edición distinta desincronizará los efectos.`,[{text:'Cancelar',style:'cancel'},{text:'Es el mismo video',onPress:accept}]); else accept();
    } catch(e) {Alert.alert('No se pudo abrir el video',e.message);} finally {setBusy(false);}
  }
  async function start() {
    clearDemo();player.pause();
    if(!project || !asset) return;
    if(native) {
      if(!available && enabled) {Alert.alert('Vibración no disponible','Este dispositivo no anuncia soporte de Core Haptics. Puedes desactivar los efectos para ver el video.');return;}
      setBusy(true);
      try { await native.playVideo(asset.uri,JSON.stringify(project),enabled); } catch(e) {Alert.alert('No se pudo reproducir',e.message);} finally {setBusy(false);}
    } else { if(player.duration && Math.abs(player.duration-project.video.duration)>1) Alert.alert('Duración diferente','Comprueba que este sea el mismo video que usaste en el editor.'); lastTime.current=player.currentTime-0.001;player.play(); }
  }
  async function testEffect(effect) {
    player.pause();clearDemo();
    if(native) {try {await native.preview(JSON.stringify({...effect,duration:Math.min(effect.duration,3)}));} catch(e) {Alert.alert('Prueba háptica',e.message);} return;}
    if(!enabled) return;
    previewPulses({...effect,duration:Math.min(effect.duration,3)}).forEach(p => timers.current.push(setTimeout(() => impact(p.intensity),(p.time-effect.start)*1000)));
  }
  function seek(delta) {player.pause();seekingUntil.current=Date.now()+300;player.currentTime=Math.max(0,Math.min(player.duration || project.video.duration,player.currentTime+delta));lastTime.current=player.currentTime;setTime(player.currentTime);}
  return <SafeAreaView style={s.safe}><ScrollView contentContainerStyle={s.page}>
    <View style={s.header}><Text style={s.logo}>〰</Text><Text style={s.brand}>haptic<Text style={{fontWeight:'400',color:'#a3af9b'}}>studio</Text></Text><Text style={s.badge}>iPHONE</Text></View>
    <Text style={s.eyebrow}>DEL EDITOR A TUS MANOS</Text><Text style={s.title}>Ahora, siéntelo.</Text><Text style={s.subtitle}>Abre tu proyecto y dale una nueva dimensión al video.</Text>
    <View style={s.notice}><Text style={s.noticeTitle}>{native ? available ? '● Core Haptics disponible' : '○ Vibración no disponible en este dispositivo' : '◌ Prueba básica · Expo Go'}</Text><Text style={s.note}>{native ? 'Motor nativo con intensidad, nitidez y patrones continuos. La sincronización debe validarse en tu iPhone.' : 'Sentirás pulsos aproximados. Expo Go no reproduce vibraciones continuas ni nitidez y puede introducir retrasos. Para evaluar el resultado final usaremos la compilación nativa.'}</Text></View>
    <View style={s.card}><Text style={s.step}>01 / TU PROYECTO</Text><Text style={s.cardTitle}>{project?.name || 'Trae tu primera experiencia'}</Text><Text style={s.note}>{project ? `${project.effects.length} efectos · ${formatTime(project.video.duration)}` : 'Copia el .haptic.json guardado en tu PC a Archivos o iCloud Drive en el iPhone.'}</Text><Button title={project ? 'Cambiar proyecto' : 'Abrir .haptic.json'} onPress={pickProject} disabled={busy} secondary={!!project} /></View>
    <View style={s.card}><Text style={s.step}>02 / EL MISMO VIDEO</Text><Text style={s.cardTitle} numberOfLines={2}>{asset?.name || 'Conecta imagen y sensación'}</Text><Text style={s.note}>{project ? `Archivo original: ${project.video.name || 'sin nombre'}` : 'Primero abre un proyecto.'}</Text><Button title={asset ? 'Cambiar video' : 'Elegir video en Archivos'} onPress={pickVideo} disabled={!project || busy} secondary /><Text style={s.small}>Se crea una copia temporal local. Para películas largas, deja espacio libre suficiente en el iPhone.</Text></View>
    {asset && !native && <View style={s.card}><VideoView player={player} style={s.video} nativeControls={false} contentFit="contain" /><View style={s.row}><Text style={s.time}>{formatTime(time)} / {formatTime(player.duration || project.video.duration)}</Text><Text style={s.active}>{active}</Text></View><View style={s.row}><Button title="−5 s" secondary onPress={() => seek(-5)} /><Button title={playing ? 'Pausar' : 'Reproducir'} onPress={playing ? () => player.pause() : start} /><Button title="+5 s" secondary onPress={() => seek(5)} /></View></View>}
    {!!playerError && <Text style={s.error}>{playerError}</Text>}
    <View style={s.row}><View><Text style={s.cardTitle}>Efectos hápticos</Text><Text style={s.small}>Sostén el iPhone en la mano</Text></View><Switch value={enabled} onValueChange={setEnabled} trackColor={{true:'#728f46'}} thumbColor={enabled ? '#c4f27a' : '#b0b9aa'} /></View>
    {native && <Button title="▶ Reproducir video y efectos" onPress={start} disabled={!project || !asset || busy} />}
    {busy && <ActivityIndicator color="#c4f27a" style={{margin:15}} />}
    <Text style={[s.step,{marginTop:28}]}>PRUEBA LAS SENSACIONES</Text><View style={s.demo}>{demo.map(e => <Pressable accessibilityRole="button" key={e.type} onPress={() => testEffect(e)} disabled={busy || !enabled} style={s.chip}><Text style={s.chipText}>{effectNames[e.type]}</Text></Pressable>)}</View>
    {project && <View style={s.card}><Text style={s.step}>PRIMEROS EFECTOS DEL PROYECTO</Text>{project.effects.slice(0,12).map(e => <View key={e.id} style={s.effectRow}><Text style={s.time}>{formatTime(e.start)}</Text><Text style={s.effectName}>{effectNames[e.type]} · {e.intensity}%</Text><Pressable accessibilityRole="button" accessibilityLabel={`Probar ${effectNames[e.type]}`} disabled={busy || !enabled} onPress={() => testEffect({...e,start:0})}><Text style={s.testLink}>Probar ↗</Text></Pressable></View>)}{project.effects.length>12 && <Text style={s.note}>Y {project.effects.length-12} efectos más. Todos se reproducen con el video.</Text>}</View>}
    <Text style={s.footer}>Archivos locales · Sin subir tu video{!native ? '\nSi no sientes pulsos, revisa que el ahorro de batería esté desactivado y que la vibración esté habilitada.' : ''}</Text>
  </ScrollView></SafeAreaView>;
}
const s=StyleSheet.create({safe:{flex:1,backgroundColor:'#111511'},page:{padding:20,paddingBottom:45,gap:17,maxWidth:650,width:'100%',alignSelf:'center'},header:{flexDirection:'row',alignItems:'center',gap:8,marginBottom:22},logo:{backgroundColor:'#c4f27a',borderRadius:10,paddingHorizontal:8,fontSize:28,color:'#223019'},brand:{fontSize:24,fontWeight:'800',color:'#eef3e9',letterSpacing:-1},badge:{color:'#b0c89a',fontSize:9,borderColor:'#3c4e32',borderWidth:1,borderRadius:4,padding:4,marginLeft:'auto'},eyebrow:{fontSize:9,letterSpacing:2,color:'#91a182'},title:{fontSize:36,fontWeight:'700',color:'#eef3e9',letterSpacing:-1,marginTop:-7},subtitle:{fontSize:14,lineHeight:22,color:'#92a087',marginTop:-6},notice:{borderColor:'#4a5c35',borderWidth:1,borderRadius:12,padding:15,backgroundColor:'#222c1b',gap:6},noticeTitle:{fontSize:12,fontWeight:'600',color:'#c4f27a'},note:{fontSize:12,lineHeight:19,color:'#a1b094'},card:{padding:17,backgroundColor:'#1b2218',borderRadius:14,borderWidth:1,borderColor:'#34402d',gap:11},step:{fontSize:9,letterSpacing:1.6,color:'#98ac86',fontWeight:'600'},cardTitle:{fontSize:16,fontWeight:'600',color:'#e0e9d9'},button:{backgroundColor:'#c4f27a',borderRadius:9,minHeight:46,padding:12,alignItems:'center',justifyContent:'center'},buttonText:{color:'#213017',fontSize:13,fontWeight:'700'},secondary:{backgroundColor:'#283321',borderWidth:1,borderColor:'#455737'},small:{fontSize:10,lineHeight:16,color:'#849675'},row:{flexDirection:'row',justifyContent:'space-between',alignItems:'center',gap:8},video:{width:'100%',aspectRatio:16/9,borderRadius:8,backgroundColor:'#090c08'},time:{fontSize:11,color:'#a6b997',fontVariant:['tabular-nums']},active:{fontSize:11,color:'#c4f27a'},error:{color:'#f0aa93',fontSize:12},demo:{flexDirection:'row',flexWrap:'wrap',gap:9},chip:{paddingVertical:13,paddingHorizontal:16,borderRadius:8,backgroundColor:'#283321',borderWidth:1,borderColor:'#455737'},chipText:{color:'#d8edc7',fontSize:12},effectRow:{flexDirection:'row',alignItems:'center',gap:12,paddingVertical:9,borderBottomWidth:1,borderColor:'#313e29'},effectName:{flex:1,color:'#ccdbc0',fontSize:11},testLink:{color:'#c4f27a',fontSize:11,paddingVertical:6},footer:{textAlign:'center',fontSize:10,color:'#7e916e',lineHeight:18,marginTop:10}});
