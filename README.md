 <div align="center">

# 🔋 Battery Monitor

### Firmware bare-metal para PIC16F877A

*Monitorización, clasificación y protección de baterías de 12 V en sistemas fotovoltaicos aislados.*

![MCU](https://img.shields.io/badge/MCU-PIC16F877A-02679a?style=for-the-badge&logo=microchip&logoColor=white)
![Language](https://img.shields.io/badge/ASM-MPASM-f39c12?style=for-the-badge)
![IDE](https://img.shields.io/badge/MPLAB_X-v5.35-cc0000?style=for-the-badge)
![Sim](https://img.shields.io/badge/Proteus-8-004c99?style=for-the-badge)
![Status](https://img.shields.io/badge/Estado-Completado-2ea44f?style=for-the-badge)

**Universidad Pedagógica y Tecnológica de Colombia — UPTC**

**Ingeniería Electrónica · Electrónica Digital II · 2026**

</div>

---

## 📑 Tabla de Contenidos

- [📌 Descripción General](#-descripción-general)
- [🚀 Aspectos Destacados](#-aspectos-destacados-de-ingeniería)
- [🔄 Arquitectura del Firmware](#-arquitectura-del-firmware)
- [🔋 Máquina de Estados](#-máquina-de-estados-de-la-batería)
- [🔌 Control de Carga e Histéresis](#-control-de-carga-e-histéresis)
- [⏱️ Base de Tiempo — Timer1](#️-diseño-de-la-base-de-tiempo--timer1)
- [📊 Parámetros del Grupo](#-parámetros-de-configuración-del-grupo)
- [🔬 Adquisición Analógica](#-adquisición-y-conversión-analógica)
- [🖥️ Interfaz LCD](#️-interfaz-lcd-16x2)
- [📡 Comunicación Serial](#-comunicación-serial--usart)
- [🔌 Pinout de Hardware](#-interfaz-de-hardware--pinout)
- [📁 Estructura del Repositorio](#-estructura-del-repositorio)
- [🧪 Verificación y Validación](#-verificación-y-validación)
- [🛠️ Herramientas de Desarrollo](#️-herramientas-de-desarrollo)
- [📈 Calibración Experimental](#-calibración-experimental)
- [👥 Autores y Créditos](#-autores-y-créditos)
- [📌 Estado del Proyecto](#-estado-del-proyecto)

---

## 📌 Descripción General

Este proyecto implementa un sistema embebido de **monitorización y protección de una batería de 12 V** para aplicaciones fotovoltaicas aisladas, utilizando el microcontrolador **Microchip PIC16F877A** y programación de bajo nivel en **lenguaje ensamblador MPASM**.

El firmware:

- Adquiere la tensión de la batería mediante el **ADC**.
- Procesa **ocho muestras consecutivas** y calcula una estimación en **décimas de voltio**.
- Identifica cuatro estados operativos: `CARGADA`, `NORMAL`, `BAJA` y `CRITICA`.
- Implementa **protección de carga** con confirmación temporal e **histéresis**, controlando un relé de 5 V.
- Muestra la información en una **LCD 16×2**.
- Transmite registros en **formato CSV** por USART y atiende consultas seriales.

### 🔧 Periféricos integrados

| Periférico | Uso |
| :--- | :--- |
| 🎛️ ADC 10 bits | Adquisición analógica |
| ⏱️ Timer1 16 bits | Sincronización temporal |
| ⚡ Interrupciones HW | Banderas de temporización |
| 🖥️ LCD 16×2 (4 bits) | Interfaz de usuario |
| 📡 USART | TX/RX serial |
| 💡 Salidas digitales | LEDs, zumbador, relé |
| 🔢 Conversión BCD | Rutinas binario → decimal |
| 📖 Tablas `DT` / `RETLW` | Caracteres y textos |

---

## 🚀 Aspectos Destacados de Ingeniería

> Un vistazo rápido a las decisiones de diseño más relevantes.

- 🎯 **Adquisición analógica:** ocho conversiones consecutivas del canal `AN0`, usando `ADRESH` y promedio con redondeo.
- 🧮 **Procesamiento entero:** conversión ADC → décimas de voltio con multiplicación 8×8 bits y aritmética entera.
- ⏱️ **Sincronización por Timer1:** interrupciones nominales de 500 ms con preescalador `1:8` y recarga `0x0BDC`.
- 🛡️ **Gestión de interrupciones:** respaldo/restauración de `W`, `STATUS` y `PCLATH` en RAM común.
- 🎚️ **Clasificación en 4 estados:** umbrales configurables mediante constantes `EQU`.
- 🔌 **Protección de carga:** desconexión tras 4 lecturas consecutivas bajo el umbral.
- 🔁 **Histéresis:** reconexión automática al alcanzar el umbral de recuperación.
- 📟 **LCD HD44780:** comunicación en modo 4 bits.
- 📡 **Comunicación serial:** CSV a **2400 bit/s** y recepción de comandos.
- ❓ **Consulta serial:** respuesta al carácter `?` con umbrales y constante de escala.
- 🔢 **Conversión decimal:** rutina propia: binario de 16 bits → 5 dígitos decimales.

---

## 🔄 Arquitectura del Firmware

La implementación se concentra en un archivo principal `main.asm`, organizado en rutinas independientes de **adquisición, procesamiento, control, visualización y comunicación**.

```mermaid
flowchart TD
    A["PIC16F877A — 4 MHz"] --> B["Timer1 — ISR 500 ms"]
    B --> C["Banderas de sincronización"]
    C --> D["Lazo principal"]
    D --> E["ADC — AN0"]
    E --> F["8 conversiones"]
    F --> G["Promedio y escalado"]
    G --> H["V_DEC — Décimas de voltio"]
    H --> I["Clasificación de batería"]
    H --> J["Control de carga"]
    I --> K["LEDs RE0, RE1, RE2"]
    I --> L["Zumbador RC0"]
    J --> M["Relé RC1"]
    I --> N["LCD 16×2"]
    J --> N
    N --> O["USART — CSV"]
    O --> P["Computador"]
```

### 🕒 Organización temporal

La ISR del Timer1 ejecuta una secuencia mínima:

1. Guarda el contexto del procesador.
2. Comprueba `TMR1IF`.
3. Limpia la bandera y recarga Timer1.
4. Activa `F_MEDIO`.
5. Alterna `F_FASE`.
6. Activa `F_SEGUNDO` al completar 1 s.
7. Restaura registros y ejecuta `RETFIE`.

| Periodicidad | Operación |
| :--- | :--- |
| 500 ms | Sincronización y actualización de fase |
| 1 s | Medición ADC y procesamiento |
| 1 s | Clasificación de batería |
| 1 s | Control de carga |
| 1 s | Actualización LCD |
| 1 s | Transmisión CSV |
| 500 ms | Actualización de fase del zumbador |

💡 La ISR delega las tareas de mayor duración al lazo principal.

---

## 🔋 Máquina de Estados de la Batería

### 📋 Matriz de clasificación

| Condición | Estado | Indicación |
| :--- | :--- | :--- |
| `V ≥ V_CARG` | 🟢 CARGADA | LED verde RE0 |
| `V_BAJA ≤ V < V_CARG` | 🟡 NORMAL | LED amarillo RE1 |
| `V_CRIT ≤ V < V_BAJA` | 🔴 BAJA | LED rojo RE2 |
| `V < V_CRIT` | 🚨 CRITICA | LED rojo RE2 + zumbador |

La clasificación se ejecuta en `CLASIFICAR_BATERIA`.

El zumbador solo se activa en estado crítico, generando una señal intermitente de 1 Hz con 50 % de duty cycle mediante la bandera de fase.

---

## 🔌 Control de Carga e Histéresis

El relé en `RC1` conmuta la carga. La rutina `CONTROLAR_CARGA` aplica:

| Estado actual | Condición | Acción |
| :--- | :--- | :--- |
| Desconectada | `V ≥ V_RECON` | ✅ Reconectar carga |
| Conectada | `V < V_DESC` | ➕ Incrementar contador |
| Conectada | `V ≥ V_DESC` | 🔄 Reiniciar contador |
| Conectada | Contador = `N_CONF` | ❌ Desconectar carga |

### ⚙️ Parámetros de protección

La histéresis se define mediante:

\[
V_{RECON}=V_{DESC}+HIST
\]

Con los valores del grupo:

| Parámetro | Valor |
| :--- | :--- |
| `V_DESC` | 11.7 V |
| `HIST` | 0.6 V |
| `V_RECON` | 12.3 V |

- 🔻 Desconexión tras 4 mediciones consecutivas inferiores a 11.7 V.
- 🔢 El contador `DESCONEX` (máx. 255) se incrementa en cada evento.
- 🚦 Estado inicial: carga desconectada; primera reconexión al alcanzar `V_RECON`.

---

## ⏱️ Diseño de la Base de Tiempo — Timer1

Con cristal externo de 4 MHz:

\[
F_{osc}=4\,MHz
\]

\[
T_{cy}=\frac{4}{F_{osc}}=1\,\mu s
\]

Con preescalador 1:8:

\[
T_{incremento}=8\,\mu s
\]

\[
N=\frac{500\,000}{8}=62\,500
\]

Recarga:

\[
65536-62500=3036=0x0BDC
\]

| Parámetro | Configuración |
| :--- | :--- |
| Temporizador | Timer1 |
| Resolución | 16 bits |
| Fuente de reloj | Interna, Fosc/4 |
| Preescalador | 1:8 |
| Recarga | `0x0BDC` |
| Periodo nominal | 500 ms |
| Periodo completo | 1 segundo |

⚠️ El intervalo físico real depende también de la latencia de entrada y del tiempo de ejecución de la ISR.

---

## 📊 Parámetros de Configuración del Grupo

Calculados a partir de la semilla `S = 64` (dos últimos dígitos del código estudiantil).

| Parámetro | Fórmula | Resultado |
| :--- | :--- | :--- |
| `V_DESC` | 113 + (S mod 5) | 11.7 V |
| `HIST` | 6 + (S mod 4) | 0.6 V |
| `V_RECON` | V_DESC + HIST | 12.3 V |
| `V_CRIT` | V_DESC + 2 | 11.9 V |
| `V_BAJA` | 121 + (S mod 3) | 12.2 V |
| `V_CARG` | 125 + (S mod 4) | 12.5 V |
| `N_CONF` | 3 + (S mod 3) | 4 s |
| `VEL_SEL` | S mod 4 | 0 |
| `USART` | Según VEL_SEL | 2400 bit/s |

### 🧩 Implementación en MPASM

```asm
SEMILLA     EQU     .64
K_ESCALA    EQU     .160

V_DESC      EQU     .113 + (SEMILLA % .5)
HIST        EQU     .6   + (SEMILLA % .4)
V_RECON     EQU     V_DESC + HIST
V_CRIT      EQU     V_DESC + .2
V_BAJA      EQU     .121 + (SEMILLA % .3)
V_CARG      EQU     .125 + (SEMILLA % .4)

N_CONF      EQU     .3 + (SEMILLA % .3)
VEL_SEL     EQU     (SEMILLA % .4)

SPBRG_VAL   EQU     .103
RECARGA_T1  EQU     .3036
```

ℹ️ Las tensiones se representan en décimas de voltio (117 = 11.7 V).

ℹ️ `K_ESCALA = 160` es un valor nominal de simulación — debe recalibrarse con el montaje físico.

---

## 🔬 Adquisición y Conversión Analógica

Entrada analógica en `AN0` (pin RA0) con divisor resistivo de 22 kΩ / 10 kΩ.

### 🧱 Acondicionamiento de señal

| Componente | Valor |
| :--- | :--- |
| Resistencia superior | 22 kΩ |
| Resistencia inferior | 10 kΩ |
| Condensador de filtrado | 100 nF |
| Diodo Zener de protección | 5.1 V |

El ADC se configura con alineación a la izquierda (`ADFM = 0`), por lo que el firmware usa `ADRESH` como lectura de 8 bits.

### 📈 Promedio de muestras

\[
N_{PROM}=\frac{\sum_{i=1}^{8}N_i+4}{8}
\]

### 📐 Escalado de tensión

\[
V_{DEC}=\frac{N_{PROM}\cdot K_{ESCALA}+\frac{K_{ESCALA}}{2}+128}{256}
\]

Implementado mediante multiplicación entera 8×8 y desplazamientos — sin punto flotante.

---

## 🖥️ Interfaz LCD 16×2

El LCD opera en modo 4 bits, compatible con HD44780. La rutina `LCD_INIT` configura:

- 🔹 Interfaz de 4 bits.
- 🔹 Dos líneas.
- 🔹 Matriz de caracteres 5×8.
- 🔹 Display encendido.
- 🔹 Cursor oculto.

### 🖼️ Distribución de pantalla

```text
┌────────────────┐
│ BATERIA: 12.6 V│
│ NORMAL  CARGA:SI│
└────────────────┘
```

- Línea 1: tensión medida (un decimal).
- Línea 2: estado + condición del relé.
- Para `V < 10 V` se imprime espacio en lugar del cero de las decenas.

---

## 📡 Comunicación Serial — USART

Comunicación con un computador mediante conversor USB–TTL serial.

### ⚙️ Configuración

| Parámetro | Valor |
| :--- | :--- |
| Velocidad | 2400 bit/s |
| Bits de datos | 8 |
| Paridad | Ninguna |
| Bits de parada | 1 |
| Modo | Asíncrono |
| BRGH | 1 |
| SPBRG | 103 |
| Periodo TX | 1 s |

### 📄 Formato CSV

Cabecera:

```csv
t_s,V_bat,estado,carga,desconexiones
```

Ejemplo:

```csv
00001,12.9,CARGADA,SI,000
00002,12.9,CARGADA,SI,000
00003,12.5,NORMAL,SI,000
00004,11.8,BAJA,SI,000
00005,11.4,CRITICA,NO,001
```

### 🧾 Campos transmitidos

| Campo | Descripción |
| :--- | :--- |
| `t_s` | Tiempo transcurrido en segundos |
| `V_bat` | Tensión de batería |
| `estado` | Clasificación |
| `carga` | Estado del relé |
| `desconexiones` | Eventos acumulados |

💬 Al recibir `?` por serial, el firmware responde con la constante de escala y los umbrales configurados.

---

## 🔌 Interfaz de Hardware — Pinout

| Pin PIC16F877A | Dirección | Función |
| :--- | :--- | :--- |
| RA0/AN0 | Entrada | Medición analógica |
| RC0 | Salida | Zumbador 5 V |
| RC1 | Salida | Relé de carga 5 V |
| RC6/TX | Periférico | TX USART |
| RC7/RX | Periférico | RX USART |
| RD2 | Salida | LCD RS |
| RD3 | Salida | LCD E |
| RD4 | Salida | LCD D4 |
| RD5 | Salida | LCD D5 |
| RD6 | Salida | LCD D6 |
| RD7 | Salida | LCD D7 |
| RE0 | Salida | LED verde |
| RE1 | Salida | LED amarillo |
| RE2 | Salida | LED rojo |
| OSC1/OSC2 | — | Cristal 4 MHz |
| MCLR | Entrada | Reinicio |

### 🔧 Etapas de acondicionamiento

- 🔹 Divisor resistivo 22 kΩ / 10 kΩ.
- 🔹 Condensador 100 nF en entrada analógica.
- 🔹 Zener 5.1 V de protección.
- 🔹 2N2222 para zumbador.
- 🔹 2N2222 para relé.
- 🔹 1N4007 para la bobina del relé.
- 🔹 Resistencias limitadoras para los LEDs.

⚠️ **Consideración eléctrica:** las salidas del PIC no deben alimentar directamente el relé ni el zumbador. Usa siempre las etapas de transistor correspondientes y una alimentación apropiada.

---

## 📁 Estructura del Repositorio

```text
Monitor-Bateria-PIC16F877A/
│
├── README.md
├── LICENSE
├── .gitignore
│
├── firmware/
│   ├── src/
│   │   └── main.asm
│   ├── include/
│   │   └── parametros.inc
│   ├── build/
│   │   ├── firmware.hex
│   │   └── firmware.lst
│   └── README.md
│
├── hardware/
│   ├── esquematicos/
│   ├── datasheets/
│   └── montaje/
│
├── simulation/
│   ├── proteus/
│   └── pruebas/
│
├── calibration/
│   ├── mediciones.csv
│   ├── calculos.md
│   └── graficas/
│
├── data/
│   └── registros/
│
├── docs/
│   ├── guia-laboratorio/
│   ├── material-apoyo/
│   ├── diseno/
│   └── evidencias/
│
├── tests/
│   ├── casos-de-prueba.md
│   └── resultados-pruebas.md
│
└── presentation/
    ├── video/
    └── sustentacion.md
```

---

## 🧪 Verificación y Validación

Casos de prueba según la guía del Laboratorio 4:

| # | Verificación | Estado |
| :---: | :--- | :---: |
| 1 | Inicialización del microcontrolador | ✅ |
| 2 | Configuración del ADC | ✅ |
| 3 | Promedio de 8 muestras | ✅ |
| 4 | Conversión a décimas de voltio | ✅ |
| 5 | Clasificación CARGADA | ✅ |
| 6 | Clasificación NORMAL | ✅ |
| 7 | Clasificación BAJA | ✅ |
| 8 | Clasificación CRITICA | ✅ |
| 9 | Activación del zumbador | ✅ |
| 10 | Confirmación temporal de descarga | ✅ |
| 11 | Desconexión y reconexión de carga | ✅ |
| 12 | Funcionamiento del LCD | ✅ |
| 13 | Transmisión de registros CSV | ✅ |
| 14 | Consulta serial de parámetros | ✅ |

📝 Los resultados se registran en `tests/resultados-pruebas.md`, diferenciando simulación y montaje físico.

---

## 🛠️ Herramientas de Desarrollo

| Herramienta | Aplicación |
| :--- | :--- |
| MPLAB X IDE v5.35 | Desarrollo de firmware |
| MPASM v5.87 | Ensamblado |
| Proteus 8 Professional | Simulación electrónica |
| PICkit 3 | Programación del PIC |
| Visual Studio Code | Edición de código y documentación |
| Git / GitHub | Control de versiones |
| Terminal serial | Recepción USART |
| Excel / LibreOffice | Análisis de CSV |

### ⚙️ Compilación

1. Abrir el proyecto del PIC16F877A en MPLAB X IDE.
2. Configurar MPASM v5.87.
3. Incorporar `main.asm`.
4. Verificar las opciones de configuración del MCU.
5. Ejecutar el ensamblado.
6. Obtener el archivo `.hex`.

### 🧪 Simulación

1. Abrir el circuito en Proteus 8.
2. Seleccionar el PIC16F877A.
3. Configurar 4 MHz de reloj.
4. Cargar el `.hex`.
5. Ejecutar la simulación.
6. Variar la tensión de entrada.
7. Verificar estados, LCD, relé y zumbador.
8. Comprobar los registros USART con un terminal virtual.

---

## 📈 Calibración Experimental

La calibración ajusta la conversión entre la lectura del ADC y la tensión real de la batería.

### 📋 Datos a registrar

| Magnitud | Unidad |
| :--- | :--- |
| Resistencia superior del divisor | Ω |
| Resistencia inferior del divisor | Ω |
| VDD | V |
| Tensión de entrada | V |
| Lectura ADC | bits |
| Tensión indicada por el LCD | V |
| Tensión medida con multímetro | V |
| K_ESCALA calculado | — |

🎯 `K_ESCALA = 160` es una referencia nominal de simulación. El valor definitivo se calcula a partir de las mediciones experimentales.

---

## 👥 Autores y Créditos

| Integrante | Programa |
| :--- | :--- |
| Angela Yereth Burbano | Ingeniería Electrónica |
| Elkin Felipe Leguizamon Martinez | Ingeniería Electrónica |

| Información | Detalle |
| :--- | :--- |
| Asignatura | Electrónica Digital II |
| Docente | Ing. Andrés David Suárez Gómez |
| Institución | Universidad Pedagógica y Tecnológica de Colombia — UPTC |
| Programa | Ingeniería Electrónica — Tunja |
| Año | 2026 |

---

## 📌 Estado del Proyecto

| Hito | Estado |
| :--- | :---: |
| Configuración inicial del PIC16F877A | ✅ |
| Implementación de Timer1 | ✅ |
| Adquisición ADC | ✅ |
| Promedio de ocho muestras | ✅ |
| Conversión y escalado de tensión | ✅ |
| Clasificación de batería | ✅ |
| Control de carga con histéresis | ✅ |
| Implementación del LCD | ✅ |
| Comunicación USART | ✅ |
| Simulación completa en Proteus | ✅ |
| Montaje físico | ✅ |
| Calibración experimental | ✅ |
| Validación de los casos de prueba | ✅ |
| Registro CSV de mínimo tres minutos | ✅ |
| Documentación técnica | ✅ |
| Video y sustentación | ✅ |

---

<div align="center">

**BATTERY MONITOR — PIC16F877A**

*Bare-Metal Firmware · Embedded Systems · Electronic Instrumentation*

**UPTC — Ingeniería Electrónica · 2026**

</div>