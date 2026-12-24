// Il pannello sul Mac che accende l'accesso dal tablet.
import { $, el, icona, chiama, avvisa } from './ponte.js';
import { t } from './lingua.js';

const C = $('#collega');
let stato = { attivo: false }, scelto = 0;

export const aperto = () => !C.hidden;
export const chiudi = () => { C.hidden = true; };
C.addEventListener('mousedown', e => { if (e.target === C) chiudi(); });

export function aggiorna(nuovo) {
  stato = nuovo;
  const b = $('[data-comando=tablet]');
  b.classList.toggle('acceso', stato.attivo);
  b.title = stato.attivo ? t('Accesso dal tablet attivo (⇧⌘T)') : t('Leggi dal tablet (⇧⌘T)');
  if (aperto()) disegna();
}

export async function apri() {
  C.hidden = false;
  disegna();
  aggiorna(await chiama('tablet'));
}

const fai = async cosa => { try { aggiorna(await chiama('tablet', { fai: cosa })); } catch (e) { avvisa(e.message); } };

function disegna() {
  const { attivo, errore, codice, collegati, indirizzi = [] } = stato;
  const qui = indirizzi[Math.min(scelto, indirizzi.length - 1)];
  C.replaceChildren(el('div.pannello', {},
    el('div.capo', {}, el('h2', {}, t('Leggi dal tablet')),
      el('button.interruttore', { role: 'switch', 'aria-checked': String(!!attivo), 'aria-label': t('Accesso dal tablet'), onclick: () => fai(attivo ? 'spegni' : 'accendi') })),
    errore && el('p.guasto', {}, errore),
    !attivo && el('p', {}, t('Apre Leggio nel browser del tablet, con gli stessi appunti e le stesse note. Il Mac deve restare acceso con Leggio aperto.')),
    attivo && !qui && el('p.guasto', {}, t('Il Mac non è collegato a nessuna rete.')),
    attivo && qui && [
      indirizzi.length > 1 && el('div.scelta', { role: 'group' }, indirizzi.map((i, n) => el('button', { 'aria-pressed': String(i === qui), onclick: () => { scelto = n; disegna(); } }, i.nome))),
      el('div.invito', {},
        el('img', { src: qui.qr, alt: t('Codice QR per aprire Leggio sul tablet') }),
        el('div', {},
          el('p', {}, t('Inquadralo con la fotocamera del tablet. Oppure apri nel browser')),
          el('p.indirizzo', {}, qui.url),
          el('p', {}, t('e scrivi il codice')),
          el('p.codice', {}, codice))),
      el('p', {}, qui.nome === 'Tailscale' ? t('Funziona da qualsiasi rete, se anche sul tablet c’è Tailscale con lo stesso account. Il collegamento è cifrato.')
        : t('Funziona quando il tablet è sulla stessa rete Wi-Fi del Mac. Il collegamento non è cifrato: su una rete pubblica usa Tailscale.')),
      el('div.azioni', {}, el('span', {}, collegati ? collegati === 1 ? t('Un dispositivo collegato') : t('{0} dispositivi collegati', collegati) : t('Nessun dispositivo collegato')),
        el('button.pillola.spinta', { onclick: () => fai('codice') }, t('Cambia codice e scollega tutti'))),
    ]));
}
