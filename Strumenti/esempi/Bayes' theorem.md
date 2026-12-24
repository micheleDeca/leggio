# Bayes' theorem

## 📐 The formula

The theorem says how to update a belief when new evidence arrives:

$$P(H \mid E) = \frac{P(E \mid H)\,P(H)}{P(E)}$$

- $P(H)$ is the **prior**: how much you believed it before
- $P(E \mid H)$ is the **likelihood**: how probable the evidence is if the hypothesis is true
- $P(H \mid E)$ is the **posterior**: how much you believe it now

## 🩺 The medical test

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

## 🔧 The denominator

The evidence can come from both hypotheses, so its probability is a sum. The odds form avoids computing it:

$\frac{P(H \mid E)}{P(\bar H \mid E)} = \frac{P(E \mid H)}{P(E \mid \bar H)} \cdot \frac{P(H)}{P(\bar H)$

## 💻 In code

```python
def bayes(prior, sensitivity, false_positives):
    """Probability of being sick after a positive test."""
    positives = sensitivity * prior + false_positives * (1 - prior)
    return sensitivity * prior / positives

print(bayes(0.001, 0.99, 0.05))  # 0.0194...
```
