/* ============================================================
   TFG: LA TEORÍA FISCAL DEL NIVEL DE PRECIOS
   Diagnósticos, inferencia robusta y robustez avanzada

   Genera TODOS los resultados nuevos de la revisión metodológica:
     1. Diagnósticos (heterocedasticidad, autocorrelación, multicolinealidad)
     2. Wild cluster bootstrap (inferencia correcta con 14 clusters)
     3. Control de brecha de producto (curva de Phillips)
     4. Variable alternativa con CAPB (saldo primario ajustado por ciclo)
     5. Especificación dinámica con retardos

   Autor: Pablo Delgado Llamas | Tutor: Alfonso Palacio Vera
   Fuente de datos: data/cleaned/panel_eurozona.csv
   ============================================================ */

clear all
set more off
set linesize 120

* --- Ruta raíz del proyecto (editar si se ejecuta desde otra carpeta) ---
local root "."
local data "`root'/data/cleaned/panel_eurozona.csv"

* --- Crear carpetas de salida ---
cap mkdir "`root'/stata/output"
cap mkdir "`root'/stata/output/logs"
cap mkdir "`root'/stata/output/tables"

* --- Paquetes necesarios ---
foreach p in reghdfe boottest xttest3 xtserial ftools {
    capture which `p'
    if _rc != 0 ssc install `p', replace
}

log using "`root'/stata/output/logs/robustness_log.txt", replace text


/* ============================================================
   1. CARGA Y CONSTRUCCIÓN DE VARIABLES
   ============================================================ */

import delimited "`data'", varnames(1) clear case(lower)

encode id_country, gen(country_id)
xtset country_id year

* Pesos estructurales pre-crisis (solo 2007 tiene valor; se propaga por país)
bysort country_id: egen rat_dpib_07_cs = max(rat_dpib_2007)
bysort country_id: egen duration_07_cs = max(duration)

* Impulso fiscal neto y variable compuesta (definidos para todos los años)
gen deficit_impulse   = vargp - vari
gen composite_deficit = deficit_impulse / (rat_dpib_07_cs * duration_07_cs)

* Grupos y atípicos
gen piigs   = inlist(id_country,"Greece","Ireland","Italy","Portugal","Spain")
gen outlier = (id_country=="Ireland" & inlist(year,2010,2011)) | ///
              (id_country=="Greece"  & year==2014)

* Variables de robustez (escaladas a fracción para igualar la escala del IPC)
gen og     = output_gap/100
gen capb_f = capb/100
gen capb_imp       = -D.capb_f                               // +  = más déficit
gen composite_capb = capb_imp / (rat_dpib_07_cs * duration_07_cs)

* Retardos del déficit compuesto (generados ANTES de restringir la muestra)
gen cd_L1 = L.composite_deficit
gen cd_L2 = L2.composite_deficit

* Muestra de estimación
keep if year >= 2007 & year <= 2018
drop if missing(ipc) | missing(composite_deficit)
xtdescribe


/* ============================================================
   2. DIAGNÓSTICOS
   ============================================================ */

di _newline "========== DIAGNÓSTICOS =========="

* --- Heterocedasticidad: test de Wald modificado para heterocedast. de grupo ---
* (este es el test apropiado para panel; equivalente al usado en la revisión)
quietly xtreg ipc composite_deficit, fe
xttest3

* --- Heterocedasticidad: Breusch-Pagan/Koenker sobre LSDV (referencia) ---
quietly regress ipc composite_deficit i.country_id i.year
estat hettest, iid

* --- Autocorrelación serial (Wooldridge) ---
xtserial ipc composite_deficit

* --- Multicolinealidad: VIF de los componentes de la variable compuesta ---
quietly regress ipc deficit_impulse rat_dpib_07_cs duration_07_cs
estat vif


/* ============================================================
   3. WILD CLUSTER BOOTSTRAP (inferencia con 14 clusters)
   ============================================================ */

di _newline "========== WILD CLUSTER BOOTSTRAP =========="

* Nota: boottest no admite reghdfe con dos conjuntos de EF absorbidos.
* Se usa areg (absorbe país) + i.year como dummies -> coef. idéntico al two-way FE.

* M2 — two-way FE (especificación preferida), 2007-2018
areg ipc composite_deficit i.year, absorb(country_id) vce(cluster country_id)
boottest composite_deficit, reps(9999) weighttype(webb) seed(12345)

* M5 — subperíodo de crisis 2008-2011
areg ipc composite_deficit i.year if year>=2008 & year<=2011, ///
    absorb(country_id) vce(cluster country_id)
boottest composite_deficit, reps(9999) weighttype(webb) seed(12345)

* M7 — sin observaciones atípicas
areg ipc composite_deficit i.year if !outlier, ///
    absorb(country_id) vce(cluster country_id)
boottest composite_deficit, reps(9999) weighttype(webb) seed(12345)


/* ============================================================
   4. ROBUSTEZ: CONTROL DE BRECHA DE PRODUCTO (curva de Phillips)
   ============================================================ */

di _newline "========== BRECHA DE PRODUCTO =========="

areg ipc composite_deficit i.year, absorb(country_id) vce(cluster country_id)
estimates store r_nobrecha

areg ipc composite_deficit og i.year, absorb(country_id) vce(cluster country_id)
estimates store r_brecha
boottest composite_deficit, reps(9999) weighttype(webb) seed(12345)
boottest og,                reps(9999) weighttype(webb) seed(12345)


/* ============================================================
   5. ROBUSTEZ: VARIABLE ALTERNATIVA CON CAPB
   ============================================================ */

di _newline "========== VARIABLE CON CAPB (ajustado por ciclo) =========="

areg ipc composite_capb i.year, absorb(country_id) vce(cluster country_id)
boottest composite_capb, reps(9999) weighttype(webb) seed(12345)


/* ============================================================
   6. ROBUSTEZ: ESPECIFICACIÓN DINÁMICA CON RETARDOS
   ============================================================ */

di _newline "========== RETARDOS (mecanismo gradual) =========="

areg ipc composite_deficit cd_L1 cd_L2 i.year, ///
    absorb(country_id) vce(cluster country_id)

* Efecto acumulado (contemporáneo + dos retardos)
lincom composite_deficit + cd_L1 + cd_L2

* Test conjunto de significatividad de los tres términos
test composite_deficit cd_L1 cd_L2


log close
di _newline "Script completado. Log en stata/output/logs/robustness_log.txt"
