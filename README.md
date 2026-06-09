# Déficit sin inflación: la Teoría Fiscal del Nivel de Precios en la Eurozona

**Trabajo de Fin de Grado — Economía**  
**Autor:** Pablo Delgado Llamas  
**Tutor:** Alfonso Palacio Vera  
**Universidad Complutense de Madrid, 2026**

---

## Descripción

Este repositorio contiene el código de análisis empírico y los datos del TFG
*Déficit sin inflación: la Teoría Fiscal del Nivel de Precios en la Eurozona*.

El trabajo contrasta empíricamente la Teoría Fiscal del Nivel de Precios (TFNP)
en un panel de 14 países de la Eurozona durante el período 2007-2018, siguiendo
la metodología de Barro y Bianchi (2025). La variable clave es el **déficit
compuesto** — impulso fiscal ponderado por el stock y la duración de la deuda
pública en 2007 — y la variable dependiente es la inflación IPC.

El resultado central es la **heterogeneidad entre grupos de países**: el efecto
fiscal sobre la inflación apunta en la dirección predicha por la TFNP en el
núcleo de la Eurozona (β = +0,093), mientras que es negativo en los países
periféricos (interacción PIIGS: β = −0,171). Ningún coeficiente alcanza
significatividad convencional al 5 % bajo inferencia robusta por wild cluster
bootstrap, lo que se atribuye a la dominancia monetaria del BCE en el período.

---

## Estructura del repositorio

```
data/
  cleaned/
    panel_eurozona.csv       ← Panel maestro: 14 países, 2007-2018

stata/
  main_analysis.do           ← Análisis principal (7 modelos)
  robustness_checks.do       ← Diagnósticos e inferencia robusta (bootstrap)
  output/
    tables/                  ← Tablas LaTeX exportadas
    figures/                 ← Gráficos exportados en PDF
    logs/                    ← Logs de ejecución de Stata
```

---

## Datos

El panel se construye a partir de tres fuentes:

| Variable | Fuente |
|---|---|
| Gasto público (VARGP) e ingresos (VARI) | Eurostat — Government finance statistics (`gov_10a_main`) |
| Tipos de interés de los bonos del tesoro a 10 años | Eurostat |
| Ratio deuda/PIB 2007 | AMECO (European Commission) |
| Duración media de la deuda 2007 | OCDE — Economic Outlook (2019) |
| Inflación IPC e IPC subyacente | Eurostat — HICP (`prc_hicp_aind`) |
| Brecha de producto | AMECO |
| Saldo primario ajustado por ciclo (CAPB) | AMECO |

**Países incluidos:** Alemania, Austria, Bélgica, Eslovaquia, Eslovenia,
España, Finlandia, Francia, Grecia, Irlanda, Italia, Luxemburgo, Países Bajos
y Portugal. N·T ≈ 168 observaciones (panel ligeramente no balanceado).

---

## Metodología

- **Estimador:** efectos fijos de dos vías (país y año), implementado con `reghdfe`
- **Inferencia:** wild cluster bootstrap (9.999 repeticiones, pesos Webb, semilla 12345),
  implementado con `boottest` — necesario con solo 14 clusters
- **Diagnósticos:** test de Wald modificado (heterocedasticidad de grupo, `xttest3`),
  test de Wooldridge (autocorrelación serial, `xtserial`), VIF (multicolinealidad)
- **Outliers excluidos:** Irlanda 2010-2011 (recapitalización IBRC/NAMA) y
  Grecia 2014 (revisión estadística ESA2010)

---

## Ejecución

Los scripts están escritos para Stata 16 o superior. Ejecutar desde la raíz
del repositorio en el siguiente orden:

```stata
do stata/main_analysis.do        // Modelos principales + tablas LaTeX + figuras
do stata/robustness_checks.do    // Diagnósticos + bootstrap + robustez avanzada
```

Los paquetes necesarios (`reghdfe`, `estout`, `boottest`, `xttest3`, `xtserial`,
`ftools`) se instalan automáticamente desde SSC si no están disponibles.

---

## Referencia metodológica

Barro, R. J., y Bianchi, F. (2025). Fiscal influences on inflation in OECD
countries, 2020-2023. *Journal of Economic Perspectives*, *39*(1), 3-28.
https://doi.org/10.1257/jep.20231168

---

## Licencia

El código de análisis se distribuye bajo licencia MIT. Los datos son de fuentes
públicas (Eurostat, AMECO, OCDE) y su uso está sujeto a sus respectivas
condiciones de acceso.
