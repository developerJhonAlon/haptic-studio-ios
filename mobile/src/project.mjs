export const effectNames = { tap:'Golpe', heartbeat:'Latido', rise:'Creciente', rumble:'Retumbo', pulse:'Ritmo' };
export function parseProject(text) {
  if(typeof text !== 'string' || text.length > 5_000_000) throw new Error('El proyecto supera el límite de 5 MB.');
  let p;
  try { p = JSON.parse(text); } catch { throw new Error('No es un archivo JSON válido.'); }
  if(!p || p.format !== 'haptic-studio' || p.version !== 1 || typeof p.name !== 'string' || !p.video || typeof p.video.name !== 'string' || !Number.isFinite(p.video.duration) || p.video.duration <= 0 || p.video.duration > 86400 || !Array.isArray(p.effects) || p.effects.length > 10000) throw new Error('Selecciona el .haptic.json exportado por el editor de PC (versión 1, máximo 24 horas).');
  const ids = new Set();
  let segments = 0;
  const effects = p.effects.map(e => {
    if(!e || typeof e.id !== 'string' || ids.has(e.id) || !Object.hasOwn(effectNames,e.type) || !['start','duration','intensity','sharpness'].every(k => Number.isFinite(e[k])) || e.start < 0 || e.duration < 0.05 || e.start + e.duration > p.video.duration + 0.01 || e.intensity < 0 || e.intensity > 100 || e.sharpness < 0 || e.sharpness > 100) throw new Error('El proyecto contiene efectos inválidos. Vuelve a exportarlo desde el editor.');
    ids.add(e.id);
    segments += e.type === 'tap' || e.type === 'heartbeat' ? 1 : Math.ceil(e.duration/10);
    if(segments>200000) throw new Error('La pista contiene demasiados efectos largos superpuestos. Divide el proyecto en partes.');
    return {id:e.id,type:e.type,start:e.start,duration:e.duration,intensity:e.intensity,sharpness:e.sharpness};
  });
  return {format:p.format,version:1,name:p.name,video:{name:p.video.name,duration:p.video.duration},effects:effects.sort((a,b) => a.start-b.start)};
}
// Expo Go only: discrete approximations. Never presented as Core Haptics fidelity.
export function previewPulses(e) {
  if(e.intensity === 0) return [];
  if(e.type === 'tap') return [{time:e.start,intensity:e.intensity}];
  if(e.type === 'heartbeat') return [0,Math.min(0.18,e.duration*0.5)].map((t,i) => ({time:e.start+t,intensity:e.intensity*(i ? 0.7 : 1)}));
  const step=e.type === 'rumble' ? 0.12 : 0.25;
  return Array.from({length:Math.ceil(e.duration/step)},(_,i) => ({time:e.start+i*step,intensity:e.intensity*(e.type === 'rise' ? Math.max(0.15,i*step/e.duration) : 1)}));
}
export function pulseWindow(effects,from,to) {
  if(to <= from || to-from > 0.3) return [];
  const pulses=[];
  for(const e of effects) {
    if(e.start > to) break;
    if(e.start+e.duration < from || e.intensity === 0) continue;
    // Only generate pulses near the current playhead, even for long effects.
    if(e.type === 'tap' || e.type === 'heartbeat') pulses.push(...previewPulses(e).filter(p => p.time > from && p.time <= to));
    else {
      const step=e.type === 'rumble' ? 0.12 : 0.25;
      for(let i=Math.max(0,Math.floor((from-e.start)/step));e.start+i*step<=to && i*step<e.duration;i++) {
        const time=e.start+i*step;
        if(time>from) pulses.push({time,intensity:e.intensity*(e.type === 'rise' ? Math.max(0.15,i*step/e.duration) : 1)});
      }
    }
  }
  return pulses.sort((a,b) => a.time-b.time);
}
export function formatTime(t) { const n=Math.max(0,t || 0); return `${Math.floor(n/60).toString().padStart(2,'0')}:${Math.floor(n%60).toString().padStart(2,'0')}`; }
