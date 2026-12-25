# Escolhe um radar da BR-101 em Tubarão e escreve a rota de aproximação, um ponto por segundo (~100 km/h)
import math
a,o,h=-28.473194,-49.024667,238
k=math.pi/180
for d in range(1500,-400,-28):print(f'{a-d*math.cos(h*k)/111195:.6f},{o-d*math.sin(h*k)/(111195*math.cos(a*k)):.6f}')
