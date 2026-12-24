# Welcome to Leggio

## 🎯 Try it now

This is a page like any other: you can write on it, highlight it and remove it whenever you like.

1. **Select a sentence.** A bar appears: highlight it, add a note, translate it or have it explained.
2. **Move the mouse over a paragraph.** The pencil beside it changes it. The buttons below add something: write it yourself, ask Claude or get a drawing.
3. **Press ⌘D** to set a bookmark. Your reading position saves itself anyway.
4. **Click the time at the bottom right** if you'd rather not see it.

<aside>
💡 Your notes stay attached to the text. If you change the page in Notion and import it again, you'll find them where you left them.
</aside>

## 📐 Bayes' theorem

A sample of real study notes. The theorem says how to update a belief when new evidence arrives:

$$P(H \mid E) = \frac{P(E \mid H)\,P(H)}{P(E)}$$

- $P(H)$ is the **prior**: how much you believed it before
- $P(E \mid H)$ is the **likelihood**: how probable the evidence is if the hypothesis is true
- $P(H \mid E)$ is the **posterior**: how much you believe it now

### The medical test

A disease affects 1 person in 1000. The test catches 99% of sick people and is wrong on 5% of healthy ones. If the test is positive, how likely is it that you are sick?

| | Sick | Healthy | Total |
| --- | --- | --- | --- |
| People | 100 | 99,900 | 100,000 |
| Positive test | 99 | 4,995 | 5,094 |

$$P(S \mid +) = \frac{99}{5094} \approx 0.019$$

Less than **2%**. There are so many healthy people that even a small error rate produces a lot of false positives.

<aside>
🎯 **Exam one-liner:** the posterior depends on the base rate, not only on how accurate the test is.
</aside>

## 🔧 A formula broken on purpose

Sometimes formulas arrive badly written. This one is missing a brace: click it to fix it.

$\frac{P(E \mid H)\,P(H)}{P(E)$

## 💻 Code too

```python
def bayes(prior, sensitivity, false_positives):
    """Probability of being sick after a positive test."""
    positives = sensitivity * prior + false_positives * (1 - prior)
    return sensitivity * prior / positives

print(bayes(0.001, 0.99, 0.05))  # 0.0194...
```

## 📥 What's next

Drag a Notion export, a PDF, a Word file or whatever you have into the window. In Settings (⌘,) you choose the language and the look, and connect Claude.
