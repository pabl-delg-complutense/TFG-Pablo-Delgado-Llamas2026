/* ============================================================
   TFG: LA TEORÍA FISCAL DEL NIVEL DE PRECIOS
   Análisis empírico: Influencias fiscales en la inflación
   de la Eurozona durante la crisis de 2008
   
   Autor: Pablo Delgado Llamas
   Tutor: Alfonso Palacio Vera
   Fecha: 2026
   ============================================================ */

clear all
set more off
set linesize 120

* --- Rutas relativas al directorio raíz del proyecto ---

local root "."
local data    "`root'/data/cleaned"
local tables  "`root'/stata/output/tables"
local figures "`root'/stata/output/figures"
local logs    "`root'/stata/output/logs"

* Crear carpetas de salida si no existen
cap mkdir "`root'/stata/output"
cap mkdir "`tables'"
cap mkdir "`figures'"
cap mkdir "`logs'"

* Instalar paquetes necesarios (solo la primera vez)
capture which reghdfe
if _rc != 0 ssc install reghdfe, replace
capture which estout
if _rc != 0 ssc install estout, replace

* Abrir log
log using "`logs'/stata_log.txt", replace text


/* ============================================================
   1. CARGA Y PREPARACIÓN DE DATOS
   ============================================================ */

* Panel maestro verificado (Eurostat + duración + AMECO), fuente única del análisis.
* Columnas: id_country year vargp vari ipc core_ipc rat_dpib_2007 duration output_gap capb
import delimited "`data'/panel_eurozona.csv", varnames(1) case(lower) clear

* Renombrar las dos variables cuyo nombre difiere; el resto ya es correcto tras case(lower)
rename id_country    country
rename rat_dpib_2007 rat_dpib_07 // Ratio Deuda/PIB en 2007 (nivel pre-crisis)
rename duration      duration_07 // Duración media de la deuda en 2007 (años)

* Declarar como panel
encode country, gen(country_id)
label var country_id "Identificador de país (numérico)"
xtset country_id year


/* ============================================================
   2. CONSTRUCCIÓN DE VARIABLES CLAVE
   ============================================================ */

* --- 2a. Rellenar rat_dpib_07 y duration_07 para todos los años ---
* Solo tienen valor en 2007; las propagamos como característica fija del país

bysort country_id: egen rat_dpib_07_cs = max(rat_dpib_07)
bysort country_id: egen duration_07_cs = max(duration_07)

label var rat_dpib_07_cs "Ratio Deuda/PIB en 2007 (fija por país)"
label var duration_07_cs "Duración media deuda en 2007 (fija por país, años)"

* --- 2b. Impulso fiscal: cambio en el déficit ---
* Un valor positivo = el déficit AUMENTA (gasto sube más que ingresos, o ingresos caen)
gen deficit_impulse = vargp - vari
label var deficit_impulse "Impulso fiscal: ΔGasto − ΔIngresos (% PIB)"

* --- 2c. Variable compuesta (composite deficit) ---
* Fórmula de Barro & Bianchi (2025), Ec. (12): la variable es la INFLACIÓN IMPLÍCITA
* que revaloriza la deuda ante el impulso fiscal. El impulso se DIVIDE por (D/PIB × Duración):
* un mismo impulso implica MENOS inflación cuanto mayor es la deuda y su duración
* (hay más base y más tiempo sobre los que repartir el ajuste de precios).
* composite_deficit_it = deficit_impulse_it / (D/PIB_2007_i × Duration_2007_i)
gen composite_deficit = deficit_impulse / (rat_dpib_07_cs * duration_07_cs)
label var composite_deficit "Déficit compuesto: impulso / (D/PIB_07 × Duración_07)"

* --- 2d. Dummy PIIGS ---
* Analogía con la dummy de "países fronterizos con Rusia" de Barro & Bianchi (2023)
* para capturar si los países con tensiones de deuda soberana se comportan distinto
gen piigs = (country == "Greece" | country == "Ireland" | ///
             country == "Italy"  | country == "Portugal" | ///
             country == "Spain")
label var piigs "1 = País PIIGS (Grecia, Irlanda, Italia, Portugal, España)"

* Interacción composite_deficit × PIIGS
gen cd_x_piigs = composite_deficit * piigs
label var cd_x_piigs "Déficit compuesto × PIIGS (interacción)"

* --- 2e. Restricción muestral ---
* Periodo: crisis y recuperación (2007-2018)
* VARGP/VARI ahora cubren 2002-2018 gracias a Eurostat Sheet 35/36
* Restringimos a 2007 en adelante para alinearnos con la crisis y con la
* disponibilidad de rat_dpib_07 y duration_07 (que solo tienen sentido
* como condiciones pre-crisis desde 2007)
keep if year >= 2007 & year <= 2018
drop if missing(ipc) | missing(composite_deficit)

* Verificar panel
xtdescribe
di "Observaciones totales: " _N

* Diagnóstico: qué años tienen composite_deficit no-missing
di _newline "--- Años con datos de composite_deficit ---"
tab year if !missing(composite_deficit)
di "--- Observaciones por país ---"
tab country if !missing(composite_deficit)


/* ============================================================
   3. ESTADÍSTICAS DESCRIPTIVAS
   ============================================================ */

di _newline "========== ESTADÍSTICAS DESCRIPTIVAS =========="

estpost summarize ipc core_ipc deficit_impulse composite_deficit ///
                  rat_dpib_07_cs duration_07_cs piigs, detail

esttab using "`tables'/tabla1_descriptivos.tex", ///
    cells("mean(fmt(3) label(Media)) sd(fmt(3) label(SD)) min(fmt(3) label(Min)) max(fmt(3) label(Max)) count(fmt(0) label(N))") ///
    nomtitle noobs replace ///
    title("Estadísticas descriptivas - Eurozona 2007-2018") ///
    label

* Descriptivos por PIIGS vs. no-PIIGS
di _newline "--- Medias por grupo PIIGS ---"
tabstat ipc composite_deficit deficit_impulse, by(piigs) stat(mean sd n) format(%7.4f)

* Evolución temporal de la inflación media
di _newline "--- Inflación media por año ---"
tabstat ipc, by(year) stat(mean) format(%7.4f)


/* ============================================================
   4. REGRESIONES PRINCIPALES
   ============================================================ */

di _newline "========== REGRESIONES PRINCIPALES =========="

* -------------------------------------------------------
* Modelo 1: Solo efectos fijos de país (within estimator)
* -------------------------------------------------------
xtreg ipc composite_deficit, fe vce(robust)
estimates store m1
estadd local fe_pais  "Sí"
estadd local fe_anio  "No"
estadd local muestra  "Completa"

* -------------------------------------------------------
* Modelo 2: Efectos fijos de país y año (two-way FE)
* Especificación preferida — controla shocks macroeconómicos comunes
* -------------------------------------------------------
reghdfe ipc composite_deficit, absorb(country_id year) vce(cluster country_id)
estimates store m2
estadd local fe_pais  "Sí"
estadd local fe_anio  "Sí"
estadd local muestra  "Completa"

* -------------------------------------------------------
* Modelo 3: Two-way FE + dummy PIIGS + interacción
* ¿Tienen los países con tensiones soberanas un efecto mayor?
* -------------------------------------------------------
reghdfe ipc composite_deficit piigs cd_x_piigs, ///
    absorb(country_id year) vce(cluster country_id)
estimates store m3
estadd local fe_pais  "Sí"
estadd local fe_anio  "Sí"
estadd local muestra  "Completa"

* -------------------------------------------------------
* Modelo 4: Robustez — inflación subyacente como dependiente
* Descarta efectos de energía/alimentos (más directamente fiscal)
* -------------------------------------------------------
reghdfe core_ipc composite_deficit, absorb(country_id year) vce(cluster country_id)
estimates store m4
estadd local fe_pais  "Sí"
estadd local fe_anio  "Sí"
estadd local muestra  "Completa (IPC subyacente)"

* -------------------------------------------------------
* Modelo 5: Sub-periodo — pico de crisis (2008-2011)
* Análisis deliberado del periodo de expansión fiscal aguda, donde la teoría
* predice que el canal fiscal debería ser más visible
* -------------------------------------------------------
reghdfe ipc composite_deficit if year >= 2008 & year <= 2011, ///
    absorb(country_id year) vce(cluster country_id)
estimates store m5
estadd local fe_pais  "Si"
estadd local fe_anio  "Si"
estadd local muestra  "2008-2011 (crisis aguda)"

* -------------------------------------------------------
* Modelo 6: Solo países del núcleo (no-PIIGS)
* Comprueba si el efecto es robusto al excluir los países
* con tensiones soberanas extremas — complementa al M3
* -------------------------------------------------------
reghdfe ipc composite_deficit if piigs == 0, ///
    absorb(country_id year) vce(cluster country_id)
estimates store m6
estadd local fe_pais  "Si"
estadd local fe_anio  "Si"
estadd local muestra  "Solo nucleos (no-PIIGS)"

* -------------------------------------------------------
* Modelo 7: Robusto — excluye observaciones atípicas
* Irlanda 2010-2011: +/-18 ppt por recapitalizacion bancaria (IBRC/NAMA)
* Grecia 2014: -12.4 ppt revisión estadística ESA2010
* Estos no son impulsos fiscales discrecionales; distorsionan composite_deficit
* -------------------------------------------------------
gen outlier = (country == "Ireland" & (year == 2010 | year == 2011)) | ///
              (country == "Greece"  & year == 2014)
label var outlier "1 = observacion con cambio >10 ppt (no discrecional)"

reghdfe ipc composite_deficit if !outlier, ///
    absorb(country_id year) vce(cluster country_id)
estimates store m7
estadd local fe_pais  "Si"
estadd local fe_anio  "Si"
estadd local muestra  "Sin atipicos (sin IRL10-11 ni GRC14)"


/* ============================================================
   5. EXPORTAR TABLAS A LaTeX
   ============================================================ */

* --- Tabla 2: Resultados principales (modelos 1-4) ---
esttab m1 m2 m3 m4 using "`tables'/tabla2_resultados_principales.tex", ///
    b(4) se(4) ///
    keep(composite_deficit piigs cd_x_piigs) ///
    varlabels(composite_deficit "Déficit compuesto" ///
              piigs            "PIIGS" ///
              cd_x_piigs       "Déficit compuesto × PIIGS") ///
    stats(fe_pais fe_anio N r2_within, ///
          labels("EF Pais" "EF Anio" "Observaciones" "R2 within") ///
          fmt(%12s %12s %9.0f %9.4f)) ///
    mtitles("(1) EF Pais" "(2) Two-way FE" "(3) PIIGS" "(4) IPC Subyacente") ///
    title("Influencias fiscales en la inflacion de la Eurozona (2007-2018)") ///
    addnotes("Errores estandar clusterizados a nivel de pais entre parentesis (14 clusters)." ///
             "Sin asteriscos de significatividad: con 14 clusters los p-valores asintoticos" ///
             "sobre-rechazan; la inferencia valida es el wild cluster bootstrap (ver" ///
             "robustness_checks.do y resultados_corregidos.txt)." ///
             "Variable dependiente: inflacion IPC (salvo modelo 4, IPC subyacente)." ///
             "Deficit compuesto = (DeltaGasto - DeltaIngresos) / (D/PIB2007 x Duracion2007).") ///
    nonumbers replace

* --- Tabla 3: Análisis de robustez (modelos 5-7) ---
esttab m5 m6 m7 using "`tables'/tabla3_subperiodos.tex", ///
    b(4) se(4) ///
    keep(composite_deficit) ///
    varlabels(composite_deficit "Déficit compuesto") ///
    stats(fe_pais fe_anio N r2_within, ///
          labels("EF Pais" "EF Anio" "Observaciones" "R2 within") ///
          fmt(%12s %12s %9.0f %9.4f)) ///
    mtitles("(5) Crisis 2008-2011" "(6) Solo nucleo (no-PIIGS)" "(7) Sin atipicos") ///
    title("Robustez: sub-periodo, muestra restringida y sin atipicos") ///
    addnotes("Errores estandar clusterizados a nivel de pais entre parentesis (14 clusters)." ///
             "Sin asteriscos: la significatividad se evalua por wild cluster bootstrap" ///
             "(ver robustness_checks.do y resultados_corregidos.txt)." ///
             "Variable dependiente: inflacion IPC." ///
             "Modelo 6: solo nucleo (no-PIIGS). Modelo 7 excluye Irlanda 2010-2011 y Grecia 2014" ///
             "(cambios >10 ppt en gasto por recapitalizaciones/revisiones no discrecionales).") ///
    nonumbers replace


/* ============================================================
   6. GRÁFICOS DE DIAGNÓSTICO
   ============================================================ */

* --- Scatter: déficit compuesto vs. inflación, por grupo (núcleo vs PIIGS) ---
* Visualiza el hallazgo central: pendiente POSITIVA en el núcleo (dirección TFNP)
* y NEGATIVA en la periferia. Las pendientes son ilustrativas, no significativas al 5%.
twoway (scatter ipc composite_deficit if piigs==0, mcolor(navy)      msymbol(circle_hollow)) ///
       (scatter ipc composite_deficit if piigs==1, mcolor(cranberry) msymbol(triangle_hollow)) ///
       (lfit    ipc composite_deficit if piigs==0, lcolor(navy)      lwidth(medthick)) ///
       (lfit    ipc composite_deficit if piigs==1, lcolor(cranberry) lwidth(medthick) lpattern(dash)), ///
    xtitle("Déficit compuesto", size(medsmall)) ///
    ytitle("Inflación IPC", size(medsmall)) ///
    legend(order(1 "Núcleo (no-PIIGS)" 2 "PIIGS") ring(0) pos(1) size(small)) ///
    graphregion(color(white)) bgcolor(white)
graph export "`figures'/fig1_scatter_heterogeneidad.pdf", replace

* --- Serie temporal de inflación media por grupo ---
preserve
collapse (mean) ipc_media = ipc, by(year piigs)
twoway (connected ipc_media year if piigs == 0, lcolor(navy)   msymbol(circle) mcolor(navy)) ///
       (connected ipc_media year if piigs == 1, lcolor(cranberry) msymbol(triangle) mcolor(cranberry)), ///
    xline(2008, lpattern(dash) lcolor(gs10)) ///
    xtitle("Año") ytitle("Inflación IPC media") ///
    legend(label(1 "No-PIIGS") label(2 "PIIGS") ring(0) pos(1)) ///
    graphregion(color(white)) bgcolor(white)
graph export "`figures'/fig2_ipc_piigs_vs_npiigs.pdf", replace
restore


/* ============================================================
   7. RESUMEN DE RESULTADOS EN LOG
   ============================================================ */

di _newline "========== RESUMEN PARA INTERPRETACIÓN =========="
di "Modelo preferido (two-way FE, M2):"
estimates restore m2
esttab m2, b(4) se(4) star(* 0.10 ** 0.05 *** 0.01) keep(composite_deficit) noobs

di _newline "Interpretación del coeficiente de composite_deficit:"
di "Un signo POSITIVO apunta en la dirección que predice la TFNP."
di "Un signo NEGATIVO, bajo la definición de Barro y Bianchi (2025), indica que la"
di "inflación fue tan baja que aumentó el valor real de la deuda (no refuta la TFNP)."
di "La (no) significatividad debe valorarse con inferencia robusta (wild bootstrap),"
di "no solo con los p-valores asintoticos: con 14 clusters estos sobre-rechazan."


log close
di "Script completado. Tablas en stata/output/tables/ y figuras en stata/output/figures/"
