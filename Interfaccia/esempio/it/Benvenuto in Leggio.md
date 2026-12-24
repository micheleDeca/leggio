# Benvenuto in Leggio

## 🎯 Prova subito

Questa è una pagina come le altre: puoi scriverci sopra, evidenziarla e toglierla quando vuoi.

1. **Seleziona una frase.** Compare una barra: evidenzia, annota, traduci o fattela spiegare.
2. **Passa con il mouse su un paragrafo.** La matita accanto lo cambia. I tasti sotto aggiungono qualcosa: scrivi tu, chiedi a Claude o fatti fare un disegno.
3. **Premi ⌘D** per mettere un segnalibro. Il punto in cui sei arrivato si salva comunque da solo.
4. **Fai clic sul tempo in basso a destra** se non vuoi vederlo.

<aside>
💡 Le tue note restano legate al testo. Se cambi la pagina su Notion e la importi di nuovo, le ritrovi al loro posto.
</aside>

## 📐 Il teorema di Bayes

Un esempio di appunti veri. Il teorema dice come aggiornare una convinzione quando arriva una prova:

$$P(H \mid E) = \frac{P(E \mid H)\,P(H)}{P(E)}$$

- $P(H)$ è la probabilità **a priori**: quanto ci credevi prima
- $P(E \mid H)$ è la **verosimiglianza**: quanto è probabile la prova se l'ipotesi è vera
- $P(H \mid E)$ è la probabilità **a posteriori**: quanto ci credi adesso

### Il test medico

Una malattia colpisce 1 persona su 1000. Il test riconosce il 99% dei malati e sbaglia sul 5% dei sani. Se il test è positivo, qual è la probabilità di essere malati?

| | Malati | Sani | Totale |
| --- | --- | --- | --- |
| Persone | 100 | 99 900 | 100 000 |
| Test positivo | 99 | 4995 | 5094 |

$$P(M \mid +) = \frac{99}{5094} \approx 0{,}019$$

Meno del **2%**. I sani sono così tanti che anche un errore piccolo produce molti falsi positivi.

<aside>
🎯 **Frase da esame:** la probabilità a posteriori dipende dalla frequenza di base, non solo dalla precisione del test.
</aside>

## 🔧 Una formula rotta apposta

A volte le formule arrivano scritte male. Questa ha una graffa in meno: fai clic per aggiustarla.

$\frac{P(E \mid H)\,P(H)}{P(E)$

## 💻 Anche il codice

```python
def bayes(priori, sensibilita, falsi_positivi):
    """Probabilità di essere malati dopo un test positivo."""
    positivi = sensibilita * priori + falsi_positivi * (1 - priori)
    return sensibilita * priori / positivi

print(bayes(0.001, 0.99, 0.05))  # 0.0194...
```

## 📥 E adesso

Trascina nella finestra un export di Notion, un PDF, un file Word o quello che hai. In Impostazioni (⌘,) scegli la lingua, l'aspetto e colleghi Claude.
