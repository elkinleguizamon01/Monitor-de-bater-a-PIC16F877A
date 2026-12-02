&#x20;\<div align="center">

# 🔋 Battery Monitor — PIC16F877A Bare-Metal Firmware

**Firmware en lenguaje ensamblador MPASM para monitorización, clasificación y protección de baterías de 12 V en sistemas fotovoltaicos aislados.**





\


**Universidad Pedagógica y Tecnológica de Colombia — UPTC**
**Ingeniería Electrónica · Electrónica Digital II · 2026**

\</div>

---

## 📌 Descripción General

Este proyecto implementa un sistema embebido de monitorización y protección de una batería de 12 V para aplicaciones fotovoltaicas aisladas, utilizando el microcontrolador **Microchip PIC16F877A** y programación de bajo nivel en lenguaje ensamblador MPASM.

El firmware adquiere la tensión de la batería mediante el conversor analógico-digital (ADC), procesa ocho muestras consecutivas y calcula una estimación de tensión expresada en décimas de voltio.

A partir de esta medición, el sistema identifica cuatro estados operativos: `CARGADA`, `NORMAL`, `BAJA` y `CRITICA`. Adicionalmente, implementa una estrategia de protección de carga mediante confirmación temporal e histéresis, controlando un relé de 5 V.

La interfaz de usuario utiliza una pantalla LCD de 16×2 caracteres, mientras que la comunicación USART permite transmitir registros periódicos en formato CSV y consultar los parámetros de configuración mediante un comando serial.

La implementación integra los siguientes periféricos:

- ADC de 10 bits para adquisición analógica.
- Timer1 de 16 bits para sincronización temporal.
- Interrupciones de hardware.
- LCD 16×2 mediante interfaz de 4 bits.
- USART para transmisión y recepción serial.
- Salidas digitales para LEDs, zumbador y relé.
- Rutinas de conversión binario-decimal.
- Tablas de caracteres implementadas mediante instrucciones `DT` y `RETLW`.

---

## 🚀 Aspectos Destacados de Ingeniería

- **Adquisición analógica:** ocho conversiones consecutivas del canal AN0, utilizando `ADRESH` y un promedio con redondeo.

- **Procesamiento entero:** conversión de la lectura ADC a décimas de voltio mediante multiplicación de 8 × 8 bits y aritmética entera.

- **Sincronización mediante Timer1:** interrupciones periódicas nominales de 500 ms utilizando preescalador `1:8` y recarga `0x0BDC`.

- **Gestión de interrupciones:** respaldo y restauración de los registros `W`, `STATUS` y `PCLATH` en RAM común.

- **Clasificación de cuatro estados:** evaluación de umbrales configurables mediante constantes `EQU`.

- **Protección de carga:** desconexión después de cuatro lecturas consecutivas inferiores al umbral de descarga.

- **Histéresis:** reconexión automática al alcanzar el umbral de recuperación.

- **Interfaz LCD:** comunicación de cuatro bits con controlador compatible HD44780.

- **Comunicación serial:** transmisión periódica de registros CSV a 2400 bit/s y recepción de comandos.

- **Consulta de parámetros:** respuesta serial al carácter `?`, mostrando los umbrales y la constante de escala.

- **Conversión decimal:** rutina propia para transformar valores binarios de 16 bits en cinco dígitos decimales.

---

## 🔄 Arquitectura del Firmware

La implementación se concentra en un archivo principal `main.asm`, organizado mediante rutinas independientes para adquisición, procesamiento, control, visualización y comunicación.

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

### Organización temporal

El Timer1 genera una interrupción nominal cada 500 ms. La rutina de interrupción realiza las siguientes operaciones:

1. Guarda el contexto del procesador.
2. Comprueba la bandera de desbordamiento `TMR1IF`.
3. Limpia la bandera y recarga Timer1.
4. Activa `F_MEDIO`.
5. Alterna la bandera `F_FASE`.
6. Activa `F_SEGUNDO` cuando se completa un segundo.
7. Restaura los registros y retorna mediante `RETFIE`.

El programa principal utiliza estas banderas para organizar las tareas:

| Periodicidad | Operación                              |
| ------------ | -------------------------------------- |
| 500 ms       | Sincronización y actualización de fase |
| 1 segundo    | Medición ADC y procesamiento           |
| 1 segundo    | Clasificación de batería               |
| 1 segundo    | Control de carga                       |
| 1 segundo    | Actualización LCD                      |
| 1 segundo    | Transmisión CSV                        |
| 500 ms       | Actualización de fase del zumbador     |

La ISR mantiene un procesamiento reducido y delega las tareas de mayor duración al lazo principal.

---

## 🔋 Máquina de Estados de la Batería

El firmware utiliza cuatro estados mutuamente excluyentes:

```mermaid
stateDiagram-v2
    [*] --> CRITICA
    CRITICA --> BAJA : V >= V_CRIT
    BAJA --> CRITICA : V < V_CRIT
    BAJA --> NORMAL : V >= V_BAJA
    NORMAL --> BAJA : V < V_BAJA
    NORMAL --> CARGADA : V >= V_CARG
    CARGADA --> NORMAL : V < V_CARG
```

### Matriz de clasificación

| Condición              | Estado      | Salida                  |
| ---------------------- | ----------- | ----------------------- |
| `V >= V_CARG`          | **CARGADA** | LED verde RE0           |
| `V_BAJA <= V < V_CARG` | **NORMAL**  | LED amarillo RE1        |
| `V_CRIT <= V < V_BAJA` | **BAJA**    | LED rojo RE2            |
| `V < V_CRIT`           | **CRITICA** | LED rojo RE2 + zumbador |

La clasificación se ejecuta en la rutina `CLASIFICAR_BATERIA`.

El zumbador se activa únicamente en estado crítico y utiliza la bandera de fase para generar una señal intermitente de 1 Hz con un ciclo de trabajo del 50 %.

---

## 🔌 Control de Carga e Histéresis

La conexión de la carga se controla mediante un relé conectado al pin `RC1`.

La rutina `CONTROLAR_CARGA` implementa dos condiciones de funcionamiento:

| Estado actual | Condición           | Acción               |
| ------------- | ------------------- | -------------------- |
| Desconectada  | `V >= V_RECON`      | Reconectar carga     |
| Conectada     | `V < V_DESC`        | Incrementar contador |
| Conectada     | `V >= V_DESC`       | Reiniciar contador   |
| Conectada     | Contador = `N_CONF` | Desconectar carga    |

### Parámetros de protección

[
V\_{RECON}=V\_{DESC}+HIST
]

Para el grupo:

[
V\_{DESC}=11.7,V
]

[
HIST=0.6,V
]

[
V\_{RECON}=12.3,V
]

La desconexión se confirma después de cuatro mediciones consecutivas inferiores a `11.7 V`.

El contador de desconexiones `DESCONEX` se incrementa en cada evento y tiene un límite de 255.

**Estado inicial:** la carga comienza desconectada. La primera reconexión ocurre cuando la medición alcanza o supera `V_RECON`.

---

## ⏱️ Diseño de la Base de Tiempo — Timer1

El sistema utiliza un cristal externo de 4 MHz:

[
F\_{osc}=4,MHz
]

El ciclo de instrucción es:

[
T\_{cy}=\frac{4}{F\_{osc}}=1,\mu s
]

Con el preescalador de Timer1 configurado en `1:8`:

[
T\_{incremento}=8,\mu s
]

Para generar un periodo nominal de 500 ms:

[
N=\frac{500,000}{8}=62,500
]

La recarga del contador es:

[
65536-62500=3036=0x0BDC
]

| Parámetro        | Configuración   |
| ---------------- | --------------- |
| Temporizador     | Timer1          |
| Resolución       | 16 bits         |
| Fuente de reloj  | Interna, Fosc/4 |
| Preescalador     | 1:8             |
| Recarga          | `0x0BDC`        |
| Periodo nominal  | 500 ms          |
| Periodo completo | 1 segundo       |

La recarga se realiza dentro de la ISR; el intervalo físico entre interrupciones también depende de la latencia de entrada y del tiempo de ejecución de la rutina.

---

## 📊 Parámetros de Configuración del Grupo

Los parámetros se calculan mediante la semilla correspondiente a los dos últimos dígitos del código estudiantil menor de los integrantes.

**Semilla: `S = 64`**

| Parámetro | Fórmula         |  Resultado |
| --------- | --------------- | ---------: |
| `V_DESC`  | 113 + (S mod 5) |     11,7 V |
| `HIST`    | 6 + (S mod 4)   |      0,6 V |
| `V_RECON` | V_DESC + HIST   |     12,3 V |
| `V_CRIT`  | V_DESC + 2      |     11,9 V |
| `V_BAJA`  | 121 + (S mod 3) |     12,2 V |
| `V_CARG`  | 125 + (S mod 4) |     12,5 V |
| `N_CONF`  | 3 + (S mod 3)   |        4 s |
| `VEL_SEL` | S mod 4         |          0 |
| USART     | Según VEL_SEL   | 2400 bit/s |

### Implementación MPASM

```asm
SEMILLA     EQU     .64
K_ESCALA    EQU     .160

V_DESC      EQU     .113 + (SEMILLA % .5)
HIST        EQU     .6 + (SEMILLA % .4)
V_RECON     EQU     V_DESC + HIST
V_CRIT      EQU     V_DESC + .2
V_BAJA      EQU     .121 + (SEMILLA % .3)
V_CARG      EQU     .125 + (SEMILLA % .4)

N_CONF      EQU     .3 + (SEMILLA % .3)
VEL_SEL     EQU     (SEMILLA % .4)

SPBRG_VAL   EQU     .103
RECARGA_T1  EQU     .3036
```

Los valores de tensión se representan internamente en décimas de voltio. Por ejemplo, `117` representa `11.7 V`.

La constante `K_ESCALA = 160` es un valor nominal de simulación y debe ajustarse con las mediciones del montaje físico.

---

## 🔬 Adquisición y Conversión Analógica

La entrada analógica se conecta al canal `AN0`, ubicado en el pin `RA0`.

El divisor resistivo utiliza:

- Resistencia superior: 22 kΩ.
- Resistencia inferior: 10 kΩ.
- Condensador de filtrado: 100 nF.
- Diodo Zener de protección: 5,1 V.

El ADC se configura con alineación a la izquierda (`ADFM = 0`), por lo que el firmware utiliza `ADRESH` como lectura de 8 bits.

### Promedio de muestras

La rutina `MEDIR_Y_CONVERTIR` realiza ocho conversiones consecutivas:

[
N\_{PROM}=\frac{\sum\_{i=1}^{8}N_i+4}{8}
]

El término adicional permite redondear el promedio al entero más cercano.

### Escalado de tensión

El firmware calcula:

[
V\_{DEC}=
\frac{N\_{PROM}\cdot K\_{ESCALA}
+\frac{K\_{ESCALA}}{2}+128}{256}
]

Donde:

- `N_PROM`: promedio de las lecturas ADC.
- `K_ESCALA`: constante de calibración.
- `V_DEC`: tensión en décimas de voltio.

La operación se implementa mediante multiplicación entera de 8 × 8 bits y desplazamientos, sin utilizar operaciones de punto flotante.

---

## 🖥️ Interfaz LCD 16×2

El LCD funciona en modo de cuatro bits, compatible con el controlador HD44780.

La rutina `LCD_INIT` realiza la secuencia de inicialización y configura:

- Interfaz de cuatro bits.
- Dos líneas.
- Caracteres de matriz 5×8.
- Display encendido.
- Cursor oculto.

### Distribución de pantalla

```text
BATERIA: 12.6 V
NORMAL  CARGA:SI
```

La primera línea presenta la tensión medida con un decimal.

La segunda línea muestra el estado de la batería y la condición de conexión del relé.

Para tensiones inferiores a 10 V se utiliza un espacio en lugar del cero de las decenas.

---

## 📡 Comunicación Serial — USART

El PIC16F877A utiliza el módulo USART para transmitir información hacia un computador mediante un conversor USB-serial TTL.

### Configuración

| Parámetro              | Valor      |
| ---------------------- | ---------- |
| Velocidad              | 2400 bit/s |
| Bits de datos          | 8          |
| Paridad                | Ninguna    |
| Bits de parada         | 1          |
| Modo                   | Asíncrono  |
| BRGH                   | 1          |
| SPBRG                  | 103        |
| Periodo de transmisión | 1 segundo  |

### Formato CSV

El sistema transmite la siguiente cabecera:

```csv
t_s,V_bat,estado,carga,desconexiones
```

Ejemplo de registro:

```csv
00001,12.9,CARGADA,SI,000
00002,12.9,CARGADA,SI,000
00003,12.5,NORMAL,SI,000
00004,11.8,BAJA,SI,000
00005,11.4,CRITICA,NO,001
```

### Campos transmitidos

| Campo           | Descripción                       |
| --------------- | --------------------------------- |
| `t_s`           | Tiempo transcurrido en segundos   |
| `V_bat`         | Tensión de batería                |
| `estado`        | Estado de clasificación           |
| `carga`         | Estado del relé                   |
| `desconexiones` | Número acumulado de desconexiones |

El firmware también implementa una función de consulta de parámetros. Al recibir el carácter `?`, responde con la constante de escala y los umbrales configurados.

---

## 🔌 Interfaz de Hardware — Pinout

| Pin del PIC16F877A |  Dirección | Función                       |
| ------------------ | :--------: | ----------------------------- |
| `RA0/AN0`          |   Entrada  | Medición analógica            |
| `RC0`              |   Salida   | Zumbador activo de 5 V        |
| `RC1`              |   Salida   | Relé de carga de 5 V          |
| `RC6/TX`           | Periférico | Transmisión USART             |
| `RC7/RX`           | Periférico | Recepción USART               |
| `RD2`              |   Salida   | LCD RS                        |
| `RD3`              |   Salida   | LCD E                         |
| `RD4`              |   Salida   | LCD D4                        |
| `RD5`              |   Salida   | LCD D5                        |
| `RD6`              |   Salida   | LCD D6                        |
| `RD7`              |   Salida   | LCD D7                        |
| `RE0`              |   Salida   | LED verde                     |
| `RE1`              |   Salida   | LED amarillo                  |
| `RE2`              |   Salida   | LED rojo                      |
| `OSC1/OSC2`        |      —     | Cristal de 4 MHz              |
| `MCLR`             |   Entrada  | Reinicio del microcontrolador |

### Etapas de acondicionamiento

- Divisor resistivo de 22 kΩ y 10 kΩ.
- Condensador de 100 nF en la entrada analógica.
- Zener de 5,1 V para protección.
- Transistor 2N2222 para el accionamiento del zumbador.
- Transistor 2N2222 para el accionamiento del relé.
- Diodo 1N4007 para protección de la bobina del relé.
- Resistencias limitadoras para los LEDs.

**Consideración eléctrica:** las salidas del PIC no deben alimentar directamente el relé ni el zumbador. Se utilizan las etapas de transistor correspondientes y una alimentación apropiada.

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

La validación contempla los casos de prueba establecidos en la guía del Laboratorio 4.

Se verifican:

1. Inicialización del microcontrolador.
2. Configuración del ADC.
3. Adquisición y promedio de ocho muestras.
4. Conversión a décimas de voltio.
5. Clasificación CARGADA.
6. Clasificación NORMAL.
7. Clasificación BAJA.
8. Clasificación CRITICA.
9. Activación del zumbador.
10. Confirmación temporal de descarga.
11. Desconexión y reconexión de carga.
12. Funcionamiento de la pantalla LCD.
13. Transmisión de registros CSV.
14. Consulta serial de parámetros.

Los resultados deben registrarse en `tests/resultados-pruebas.md`, diferenciando las pruebas de simulación y las del montaje físico.

---

## 🛠️ Herramientas de Desarrollo

| Herramienta              | Aplicación                        |
| ------------------------ | --------------------------------- |
| MPLAB X IDE v5.35        | Desarrollo del firmware           |
| MPASM v5.87              | Ensamblado del código             |
| Proteus 8 Professional   | Simulación electrónica            |
| PICkit 3                 | Programación del PIC              |
| Visual Studio Code       | Edición de código y documentación |
| Git                      | Control de versiones              |
| GitHub                   | Desarrollo colaborativo           |
| Terminal serial          | Recepción de datos USART          |
| Excel / LibreOffice Calc | Análisis de registros CSV         |

### Compilación

1. Abrir el proyecto del PIC16F877A en MPLAB X IDE.
2. Configurar MPASM v5.87.
3. Incorporar el archivo `main.asm`.
4. Verificar las opciones de configuración del microcontrolador.
5. Ejecutar el ensamblado.
6. Obtener el archivo `.hex`.

### Simulación

1. Abrir el circuito en Proteus 8.
2. Seleccionar el PIC16F877A.
3. Configurar la frecuencia de reloj en 4 MHz.
4. Cargar el archivo `.hex`.
5. Ejecutar la simulación.
6. Variar la tensión de entrada.
7. Verificar los estados, el LCD, el relé y el zumbador.
8. Comprobar los registros USART mediante un terminal virtual.

---

## 📈 Calibración Experimental

La calibración permite ajustar la conversión entre la lectura del ADC y la tensión real de la batería.

Se deben registrar:

- Resistencia superior del divisor.
- Resistencia inferior del divisor.
- Tensión de alimentación `VDD`.
- Tensión de entrada.
- Lectura ADC.
- Tensión indicada por el LCD.
- Tensión medida con multímetro.
- Constante `K_ESCALA`.

El valor inicial de `K_ESCALA = 160` corresponde a una referencia nominal para simulación. El valor definitivo debe calcularse a partir de las mediciones experimentales.

---

## 👥 Autores y Créditos

| Integrante                       | Programa               |
| -------------------------------- | ---------------------- |
| Angela Yereth Burbano            | Ingeniería Electrónica |
| Elkin Felipe Leguizamon Martinez | Ingeniería Electrónica |

**Asignatura:** Electrónica Digital II
**Docente:** Ing. Andrés David Suárez Gómez
**Institución:** Universidad Pedagógica y Tecnológica de Colombia — UPTC
**Programa:** Ingeniería Electrónica — Tunja
**Año:** 2026

---

## 📌 Estado del Proyecto

- [x] Configuración inicial del PIC16F877A.
- [x] Implementación de Timer1.
- [x] Adquisición ADC.
- [x] Promedio de ocho muestras.
- [x] Conversión y escalado de tensión.
- [x] Clasificación de batería.
- [x] Control de carga con histéresis.
- [x] Implementación del LCD.
- [x] Comunicación USART.
- [x] Simulación completa en Proteus.
- [x] Montaje físico.
- [x] Calibración experimental.
- [x] Validación de los casos de prueba.
- [x] Registro CSV de mínimo tres minutos.
- [x] Documentación técnica.
- [x] Video y sustentación.

---

\<div align="center">

**BATTERY MONITOR — PIC16F877A**

*Bare-Metal Firmware · Embedded Systems · Electronic Instrumentation*

**UPTC — Ingeniería Electrónica · 2026**

\</div>
