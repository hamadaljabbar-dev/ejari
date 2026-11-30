"""CSS budget guard: the number of `!important` declarations inside <style> blocks must not grow.
(Lower the budget in tests/css_budget.txt whenever you remove some.)  Usage: python3 tests/css_lint.py [dist] [port]"""
import os, re, sys
D = os.path.dirname(os.path.abspath(__file__))
src = open(D + '/../src/index.html', encoding='utf-8').read()
n = sum(m.group(1).count('!important') for m in re.finditer(r'<style[^>]*>(.*?)</style>', src, re.S))
budget = int(open(D + '/css_budget.txt').read().strip())
print(f'CSS !important declarations: {n} (budget {budget})')
if n > budget:
    print(f'FAIL CSS !important grew from {budget} to {n}: use a more specific selector or the cascade order instead'); print('0/1'); sys.exit(1)
if n < budget: print(f'note: budget can be lowered to {n}')
print('PASS CSS !important within budget'); print('1/1')
