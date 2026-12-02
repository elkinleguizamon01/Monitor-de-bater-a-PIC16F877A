;==============================================================================
;  EJEMPLO C - ADC + TIMER1 CON INTERRUPCION + HISTERESIS:
;              CONTROL DE NIVEL DE UN TANQUE CON BOMBA Y ALARMA
;  Electronica Digital II - Programa de Ingenieria Electronica - UPTC Tunja
;------------------------------------------------------------------------------
;  Microcontrolador : PIC16F877A
;  Reloj            : cristal externo de 4 MHz (oscilador en modo XT)
;  Ensamblador      : MPASM v5.87 (incluido en MPLAB X IDE v5.35)
;  Simulacion       : Proteus 8 Professional
;==============================================================================
;
;  LA SITUACION
;  ------------
;  Un tanque de agua tiene un sensor de nivel que entrega 0 V con el tanque
;  vacio y 5 V con el tanque lleno. En la simulacion el sensor es un
;  potenciometro conectado a RA0/AN0. Una bomba llena el tanque. El PIC:
;   1. Mide el nivel cada 100 ms con el conversor analogico-digital (ADC).
;      La base de tiempo de 100 ms la da el Timer1 con una interrupcion.
;   2. Muestra el nivel en una barra de 3 LEDs (se encienden mas LEDs a
;      medida que sube el nivel):
;         nivel >= 25 %  -> LED1 (RE0)
;         nivel >= 50 %  -> LED1 y LED2 (RE0, RE1)
;         nivel >= 75 %  -> LED1, LED2 y LED3 (RE0, RE1, RE2)
;   3. Controla la bomba con HISTERESIS por medio de un rele (RC1):
;         la bomba se ENCIENDE cuando el nivel baja de 20 %
;         la bomba se APAGA   cuando el nivel llega a 90 %
;         entre 20 % y 90 % la bomba SIGUE COMO ESTABA.
;      Sin histeresis (un solo umbral), con el nivel cerca del umbral la
;      bomba se prenderia y apagaria muchas veces por segundo.
;   4. Activa una ALARMA DE REBOSE con CONFIRMACION TEMPORAL: si el nivel
;      esta en 96 % o mas durante 20 medidas seguidas (2 s), el zumbador
;      (RC0) suena de forma intermitente: 200 ms encendido y 200 ms apagado.
;      Una sola medida por debajo de 96 % reinicia la cuenta y apaga la
;      alarma. La confirmacion evita que una lectura aislada (ruido, una ola
;      en el tanque) dispare la alarma.
;
;  CONEXIONES
;  ----------
;   Pin del PIC         Va a
;   RA0/AN0 (pin 2) <-- cursor del potenciometro de 10 k (extremos a +5 V y
;                       GND) y condensador de 100 nF a GND
;   RE0 (pin 8)  --> 330 ohm --> LED verde    LED1 (>= 25 %) --> GND
;   RE1 (pin 9)  --> 330 ohm --> LED amarillo LED2 (>= 50 %) --> GND
;   RE2 (pin 10) --> 330 ohm --> LED rojo     LED3 (>= 75 %) --> GND
;   RC0 (pin 15) --> 1 k --> base de Q1 (2N2222); zumbador entre +5 V y el
;                     colector de Q1; emisor a GND
;   RC1 (pin 16) --> 1 k --> base de Q2 (2N2222); bobina del rele entre +5 V
;                     y el colector de Q2, con un diodo 1N4007 en paralelo
;                     (catodo hacia +5 V); emisor a GND. En paralelo con la
;                     bobina, un LED azul con 1 k indica "bomba encendida".
;                     El contacto del rele conecta una bateria de 12 V a la
;                     bomba (motor DC).
;   OSC1 (pin 13) y OSC2 (pin 14): cristal de 4 MHz, cada pin con 22 pF a GND
;   MCLR (pin 1): resistencia de 10 k a +5 V y pulsador de reinicio a GND
;  Por que transistores: un pin del PIC entrega como maximo 25 mA; la bobina
;  de un rele de 5 V consume unos 70 mA. El transistor hace de interruptor:
;  con RC1 = 1 circula por la base (5 V - 0,7 V) / 1 k = 4,3 mA y el
;  transistor conduce la corriente de la bobina. El diodo absorbe el pico
;  de tension que produce la bobina al apagarse y protege al transistor.
;
;  EL TIEMPO EN EL PIC CON UN CRISTAL DE 4 MHz
;  -------------------------------------------
;  Fosc = 4 MHz. El ciclo de instruccion es Fosc / 4 = 1 MHz -> 1 us.
;  Los perifericos que usan "Fosc/4" (como el Timer1 en modo temporizador)
;  avanzan una cuenta por cada microsegundo.
;
;  1) EL CONVERSOR ANALOGICO-DIGITAL (ADC)
;  ---------------------------------------
;  Convierte una tension de 0 a VDD (5 V) en un numero de 10 bits (0 a 1023):
;        resultado = Vin x 1024 / 5 V      (cada paso vale 5/1024 = 4,9 mV)
;  El resultado de 10 bits queda repartido en dos registros, ADRESH y ADRESL.
;  Con JUSTIFICACION A LA IZQUIERDA (ADFM = 0) los 8 bits MAS significativos
;  quedan en ADRESH:
;        ADRESH = bits 9..2 del resultado  ->  numero de 0 a 255
;        ADRESL = bits 1..0 en sus bits 7..6 (aqui no se usa)
;  Usar solo ADRESH equivale a un conversor de 8 bits: N = Vin x 256 / 5 V,
;  con pasos de 5/256 = 19,5 mV, mas que suficiente para este ejemplo.
;
;  ADCON1 (banco 1). Valor usado: b'00001110' = 0x0E
;        bit 7 ADFM  : 0 = justificado a la izquierda (8 bits utiles en ADRESH)
;        bit 6 ADCS2 : 0 (se combina con ADCS1:ADCS0 de ADCON0, ver abajo)
;        bits 5-4    : no implementados
;        bits 3-0 PCFG = 1110: SOLO AN0 es analogica; RA1..RA5 y RE0..RE2
;                      quedan como pines DIGITALES. Esto es indispensable:
;                      al encender, PORTA y PORTE son analogicos y los LEDs
;                      de PORTE no encenderian. La referencia es VDD y VSS.
;
;  ADCON0 (banco 0). Valor usado: b'01000001' = 0x41
;        bits 7-6 ADCS1:ADCS0 = 01 -> reloj del conversor = Fosc / 8.
;                      El ADC necesita un tiempo por bit (TAD) de al menos
;                      1,6 us: TAD = 8 / 4 MHz = 2 us  (cumple).
;                      La conversion tarda 12 TAD = 24 us.
;        bits 5-3 CHS = 000 -> canal AN0
;        bit 2 GO/DONE: se pone en 1 para iniciar la conversion; el ADC lo
;                      devuelve a 0 cuando termina.
;        bit 1         : no implementado
;        bit 0 ADON  : 1 = ADC encendido
;
;  Tiempo de adquisicion: antes de cada conversion, el condensador interno
;  del ADC debe cargarse a la tension de la entrada. El fabricante indica
;  unos 20 us para una fuente de hasta 10 k. Por eso se esperan 20 us antes
;  de poner GO = 1. El condensador de 100 nF en AN0 ayuda a entregar esa
;  carga de forma estable.
;
;  Umbrales en el numero N (0 a 255) que entrega ADRESH:
;        N = porcentaje x 256 / 100      (equivale a Vin x 256 / 5 V)
;        20 % ->  51   (Vin = 51 x 5 / 256 = 1,00 V)
;        25 % ->  64   (1,25 V)        50 % -> 128 (2,50 V)
;        75 % -> 192   (3,75 V)        90 % -> 230 (4,49 V)
;        96 % -> 245   (4,79 V)
;
;  2) EL TIMER1 COMO BASE DE TIEMPO
;  --------------------------------
;  El Timer1 es un contador de 16 bits (TMR1H:TMR1L) que sube de 1 en 1.
;  Al pasar de 0xFFFF a 0x0000 (desbordamiento) pone en 1 la bandera
;  TMR1IF (PIR1, bit 0) y, si la interrupcion esta habilitada, el PIC
;  interrumpe lo que esta haciendo y salta a la direccion 0x004.
;
;  T1CON (banco 0). Valor usado: b'00010001' = 0x11
;        bits 7-6        : no implementados
;        bits 5-4 T1CKPS : preescalador 00 = 1:1, 01 = 1:2, 10 = 1:4, 11 = 1:8
;                          -> 01: el Timer1 cuenta 1 vez cada 2 us
;        bit 3 T1OSCEN   : 0 = oscilador propio del Timer1 apagado
;        bit 2 T1SYNC    : no importa cuando se usa el reloj interno
;        bit 1 TMR1CS    : 0 = reloj interno (Fosc/4 = 1 MHz)
;        bit 0 TMR1ON    : 1 = Timer1 encendido
;
;  CALCULO DE LA RECARGA PARA 100 ms
;        cuentas necesarias = 100 ms / (1 us x 2) = 50 000
;        el Timer1 desborda al llegar a 65 536, asi que se carga con
;        65 536 - 50 000 = 15 536 = 0x3CB0  ->  TMR1H = 0x3C, TMR1L = 0xB0
;  En cada interrupcion se vuelve a cargar 0x3CB0. Entre el desbordamiento
;  y la recarga pasan unos 15 us (3 a 4 us para entrar a la interrupcion y
;  12 us de las instrucciones que van antes de escribir TMR1L), asi que el
;  periodo real es de unos 100,015 ms: un error de 0,015 %, que para este
;  ejemplo no tiene importancia.
;
;  3) LAS INTERRUPCIONES
;  ---------------------
;  PIE1 (banco 1), bit 0 TMR1IE: 1 = el Timer1 puede pedir interrupcion.
;  PIR1 (banco 0), bit 0 TMR1IF: bandera del Timer1. El hardware la pone
;        en 1; el PROGRAMA debe ponerla en 0 dentro de la interrupcion, o
;        el PIC volveria a entrar a la interrupcion sin parar.
;  INTCON (todos los bancos):
;        bit 7 GIE  : 1 = interrupciones habilitadas en general
;        bit 6 PEIE : 1 = habilitadas las de perifericos (el Timer1 es uno)
;  Al entrar a la interrupcion el PIC pone GIE = 0 (no se interrumpe a si
;  misma) y guarda solo la direccion de regreso. RETFIE regresa y pone
;  GIE = 1. W, STATUS y PCLATH NO se guardan solos: la rutina debe
;  guardarlos al entrar y devolverlos al salir, porque el programa
;  principal pudo quedar a mitad de una operacion que los usa.
;
;  ORGANIZACION: la interrupcion solo recarga el Timer1 y levanta la bandera
;  TICK. El programa principal espera TICK y hace el trabajo de cada 100 ms.
;  Asi la interrupcion es cortisima y el trabajo pesado no la retrasa.
;
;  COMPARAR NUMEROS SIN SIGNO
;  --------------------------
;  Para saber si NIVEL >= UMBRAL:   MOVLW UMBRAL
;                                   SUBWF NIVEL,W    ; W = NIVEL - UMBRAL
;  y se mira el bit C de STATUS:  C = 1 -> NIVEL >= UMBRAL
;                                 C = 0 -> NIVEL <  UMBRAL
;
;  OTROS DETALLES
;  --------------
;  * TRIS: 1 = entrada, 0 = salida. TRISE: el bit 4 (PSPMODE) debe quedar
;    en 0 para que PORTE funcione como puerto normal.
;  * BANKSEL elige el banco del registro que se nombra.
;  * Los registros 0x70 a 0x7F se ven en los 4 bancos: alli se guardan
;    W y STATUS en la interrupcion, porque al entrar no se sabe en que
;    banco estaba el programa.
;
;==============================================================================

        LIST    P=16F877A
        #INCLUDE <P16F877A.INC>
        ERRORLEVEL -302                 ; oculta el aviso de banco (se usa BANKSEL)

;------------------------------------------------------------------------------
;  PALABRA DE CONFIGURACION
;   _XT_OSC (cristal de 4 MHz), _WDT_OFF (sin perro guardian),
;   _PWRTE_ON (espera 72 ms al encender), _BOREN_ON (reinicio si VDD < ~4 V),
;   _LVP_OFF (RB3 normal), sin protecciones de memoria; el
;   depurador no se nombra y queda apagado.
;------------------------------------------------------------------------------
    __CONFIG _XT_OSC & _WDT_OFF & _PWRTE_ON & _BOREN_ON & _LVP_OFF & _CPD_OFF & _WRT_OFF & _CP_OFF

;------------------------------------------------------------------------------
;  NOMBRES DE PINES
;------------------------------------------------------------------------------
#DEFINE ZUMBADOR    PORTC,0             ; 1 = zumbador sonando (via Q1)
#DEFINE RELE        PORTC,1             ; 1 = bobina energizada = bomba encendida (via Q2)

;------------------------------------------------------------------------------
;  CONSTANTES (umbrales en el numero N de 0 a 255 que entrega ADRESH)
;------------------------------------------------------------------------------
N_25            EQU     D'64'           ; 25 %: LED1
N_50            EQU     D'128'          ; 50 %: LED2
N_75            EQU     D'192'          ; 75 %: LED3
N_ENCENDER      EQU     D'51'           ; bajo 20 % se enciende la bomba
N_APAGAR        EQU     D'230'          ; desde 90 % se apaga la bomba
N_REBOSE        EQU     D'245'          ; desde 96 % cuenta para la alarma
N_CONFIRMA      EQU     D'20'           ; 20 medidas seguidas (2 s) para alarmar

RECARGA_T1      EQU     D'15536'        ; 65536 - 50000: 100 ms con preescalador 1:2
                                        ; HIGH y LOW separan sus dos bytes (0x3C y 0xB0)

; bits de la variable BANDERAS
TICK            EQU     0               ; 1 = paso un periodo de 100 ms (lo pone la interrupcion)
BOMBA_ON        EQU     1               ; 1 = la bomba esta encendida
ALARMA          EQU     2               ; 1 = alarma de rebose activa

;------------------------------------------------------------------------------
;  VARIABLES
;------------------------------------------------------------------------------
        CBLOCK  0x20                    ; banco 0
        BANDERAS                        ; TICK, BOMBA_ON y ALARMA
        NIVEL                           ; ultima medida (0 a 255)
        CUENTA_TICKS                    ; sube 1 cada 100 ms; su bit 1 hace la
                                        ; intermitencia del zumbador
        CONT_ALTO                       ; medidas seguidas en 96 % o mas
        IMAGEN_E                        ; valor que se escribira en PORTE
        CONT_US                         ; contador del retardo de 20 us
        ENDC

        CBLOCK  0x70                    ; zona comun a los 4 bancos
        W_TEMP                          ; copia de W durante la interrupcion
        STATUS_TEMP                     ; copia de STATUS
        PCLATH_TEMP                     ; copia de PCLATH
        ENDC

;==============================================================================
;  VECTOR DE REINICIO
;==============================================================================
        ORG     0x000
        GOTO    INICIO

;==============================================================================
;  RUTINA DE INTERRUPCION (vector 0x004)
;  1. Guarda W, STATUS y PCLATH (en ese orden: MOVWF no cambia STATUS, y
;     SWAPF copia STATUS sin modificar sus banderas, cosa que MOVF si haria).
;  2. Si la causa es el Timer1: lo recarga, borra TMR1IF y levanta TICK.
;  3. Devuelve PCLATH, STATUS y W y regresa con RETFIE.
;==============================================================================
        ORG     0x004
ISR:
        MOVWF   W_TEMP                  ; guarda W (0x70: no importa el banco)
        SWAPF   STATUS,W                ; W = STATUS con sus mitades intercambiadas
        CLRF    STATUS                  ; banco 0 para lo que sigue
        MOVWF   STATUS_TEMP             ; guarda STATUS (intercambiado)
        MOVF    PCLATH,W
        MOVWF   PCLATH_TEMP             ; guarda PCLATH
        CLRF    PCLATH                  ; pagina 0 para los GOTO de la rutina

        BTFSS   PIR1,TMR1IF             ; fue el Timer1? entonces salta el GOTO
        GOTO    ISR_SALIR
        MOVLW   HIGH RECARGA_T1         ; 0x3C
        MOVWF   TMR1H
        MOVLW   LOW RECARGA_T1          ; 0xB0
        MOVWF   TMR1L                   ; faltan 50 000 cuentas (100 ms) para el proximo desborde
        BCF     PIR1,TMR1IF             ; borra la bandera (obligatorio)
        BSF     BANDERAS,TICK           ; avisa al programa principal

ISR_SALIR:
        MOVF    PCLATH_TEMP,W
        MOVWF   PCLATH                  ; devuelve PCLATH
        SWAPF   STATUS_TEMP,W           ; deshace el intercambio: W = STATUS original
        MOVWF   STATUS                  ; devuelve STATUS (y con el, el banco)
        SWAPF   W_TEMP,F                ; dos SWAPF devuelven W sin tocar
        SWAPF   W_TEMP,W                ; las banderas de STATUS
        RETFIE                          ; regresa y pone GIE = 1

;==============================================================================
;  PROGRAMA PRINCIPAL
;==============================================================================
INICIO:
        ;--- Banco 1: direcciones de los pines, ADC e interrupcion ------------
        BANKSEL TRISA
        MOVLW   b'00001110'             ; ADFM = 0 (izquierda), PCFG = 1110: solo AN0
        MOVWF   ADCON1                  ; analogica; PORTE y el resto de PORTA digitales
        MOVLW   b'11111111'             ; PORTA: entradas (RA0 es la entrada analogica)
        MOVWF   TRISA
        CLRF    TRISE                   ; RE0..RE2 salidas (LEDs) y PSPMODE = 0
        MOVLW   b'11111100'             ; RC0 (zumbador) y RC1 (rele) salidas
        MOVWF   TRISC
        BSF     PIE1,TMR1IE             ; permite la interrupcion del Timer1

        ;--- Banco 0: valores iniciales ---------------------------------------
        BANKSEL PORTA
        CLRF    PORTC                   ; zumbador y rele apagados
        CLRF    PORTE                   ; LEDs apagados
        CLRF    BANDERAS                ; bomba apagada, sin alarma, sin TICK
        CLRF    CUENTA_TICKS
        CLRF    CONT_ALTO

        MOVLW   b'01000001'             ; ADC: Fosc/8 (TAD = 2 us), canal AN0,
        MOVWF   ADCON0                  ; encendido (ADON = 1)

        ;--- Timer1: carga inicial y arranque ---------------------------------
        MOVLW   HIGH RECARGA_T1
        MOVWF   TMR1H
        MOVLW   LOW RECARGA_T1
        MOVWF   TMR1L
        MOVLW   b'00010001'             ; preescalador 1:2, reloj interno, encendido
        MOVWF   T1CON
        BCF     PIR1,TMR1IF             ; bandera limpia antes de habilitar

        BSF     INTCON,PEIE             ; habilita interrupciones de perifericos
        BSF     INTCON,GIE              ; habilita las interrupciones en general

;------------------------------------------------------------------------------
;  LAZO PRINCIPAL: cada vez que la interrupcion levanta TICK (cada 100 ms)
;  se mide y se actualizan la barra, la bomba y la alarma.
;------------------------------------------------------------------------------
PRINCIPAL:
        BTFSS   BANDERAS,TICK           ; TICK = 1? entonces salta el GOTO
        GOTO    PRINCIPAL               ; aun no han pasado 100 ms
        BCF     BANDERAS,TICK           ; se atiende este periodo
        INCF    CUENTA_TICKS,F

        CALL    Medir                   ; NIVEL = lectura del ADC (0 a 255)
        CALL    Barra                   ; LEDs de nivel
        CALL    Bomba                   ; control con histeresis
        CALL    Alarma                  ; confirmacion y zumbador intermitente
        GOTO    PRINCIPAL

;==============================================================================
;  Medir: una conversion del canal AN0; deja en NIVEL los 8 bits de ADRESH.
;==============================================================================
Medir:
        CALL    Retardo_20us            ; tiempo de adquisicion
        BSF     ADCON0,GO               ; inicia la conversion (GO/DONE = 1)
ESPERA_ADC:
        BTFSC   ADCON0,GO               ; GO/DONE = 0 (termino)? salta el GOTO
        GOTO    ESPERA_ADC              ; la conversion tarda 24 us
        MOVF    ADRESH,W                ; 8 bits mas significativos del resultado
        MOVWF   NIVEL
        RETURN

;==============================================================================
;  Barra: enciende RE0, RE1 y RE2 segun el nivel (barra acumulativa).
;  Primero arma el valor completo en IMAGEN_E y despues lo escribe de una
;  vez en PORTE; asi ningun LED parpadea mientras se decide.
;==============================================================================
Barra:
        CLRF    IMAGEN_E                ; empieza con todo apagado
        MOVLW   N_25
        SUBWF   NIVEL,W                 ; W = NIVEL - 64; C = 1 si NIVEL >= 64
        BTFSC   STATUS,C
        BSF     IMAGEN_E,0              ; >= 25 %: LED1
        MOVLW   N_50
        SUBWF   NIVEL,W                 ; C = 1 si NIVEL >= 128
        BTFSC   STATUS,C
        BSF     IMAGEN_E,1              ; >= 50 %: LED2
        MOVLW   N_75
        SUBWF   NIVEL,W                 ; C = 1 si NIVEL >= 192
        BTFSC   STATUS,C
        BSF     IMAGEN_E,2              ; >= 75 %: LED3
        MOVF    IMAGEN_E,W
        MOVWF   PORTE                   ; actualiza los tres LEDs a la vez
        RETURN

;==============================================================================
;  Bomba: control ON/OFF con histeresis (dos umbrales distintos).
;     bomba apagada  -> se enciende si NIVEL < N_ENCENDER (20 %)
;     bomba encendida -> se apaga   si NIVEL >= N_APAGAR  (90 %)
;  El estado se guarda en BANDERAS,BOMBA_ON y se copia al pin del rele.
;==============================================================================
Bomba:
        BTFSC   BANDERAS,BOMBA_ON       ; esta apagada? salta el GOTO
        GOTO    BOMBA_ESTA_ENCENDIDA
        ;--- apagada: hay que encenderla? ---
        MOVLW   N_ENCENDER
        SUBWF   NIVEL,W                 ; C = 1 si NIVEL >= 51
        BTFSC   STATUS,C                ; NIVEL < 51 (C = 0)? salta el RETURN
        RETURN                          ; nivel suficiente: sigue apagada
        BSF     BANDERAS,BOMBA_ON
        BSF     RELE                    ; RC1 = 1: Q2 conduce, el rele cierra, la bomba arranca
        RETURN
BOMBA_ESTA_ENCENDIDA:
        ;--- encendida: hay que apagarla? ---
        MOVLW   N_APAGAR
        SUBWF   NIVEL,W                 ; C = 1 si NIVEL >= 230
        BTFSS   STATUS,C                ; NIVEL >= 230 (C = 1)? salta el RETURN
        RETURN                          ; aun no se llena: sigue encendida
        BCF     BANDERAS,BOMBA_ON
        BCF     RELE                    ; RC1 = 0: el rele abre, la bomba se detiene
        RETURN

;==============================================================================
;  Alarma: confirmacion temporal del rebose y zumbador intermitente.
;   - Cada medida con NIVEL >= N_REBOSE suma 1 a CONT_ALTO (sin pasar de
;     N_CONFIRMA, para que no se desborde).
;   - Cualquier medida menor pone CONT_ALTO = 0 y apaga la alarma.
;   - Cuando CONT_ALTO llega a N_CONFIRMA (20 medidas = 2 s) la alarma se
;     activa.
;   - Con la alarma activa, el zumbador copia el bit 1 de CUENTA_TICKS:
;     ese bit cambia cada 2 periodos de 100 ms, asi que el zumbador queda
;     200 ms encendido y 200 ms apagado (2,5 veces por segundo).
;==============================================================================
Alarma:
        MOVLW   N_REBOSE
        SUBWF   NIVEL,W                 ; C = 1 si NIVEL >= 245
        BTFSS   STATUS,C                ; NIVEL >= 245? salta el GOTO
        GOTO    ALARMA_NIVEL_NORMAL

        MOVF    CONT_ALTO,W
        XORLW   N_CONFIRMA              ; Z = 1 si CONT_ALTO ya vale 20
        BTFSS   STATUS,Z
        INCF    CONT_ALTO,F             ; si no ha llegado a 20, suma 1
        MOVF    CONT_ALTO,W
        XORLW   N_CONFIRMA
        BTFSC   STATUS,Z                ; llego a 20? entonces activa la alarma
        BSF     BANDERAS,ALARMA
        GOTO    ALARMA_ZUMBADOR

ALARMA_NIVEL_NORMAL:
        CLRF    CONT_ALTO               ; se rompe la racha de medidas altas
        BCF     BANDERAS,ALARMA

ALARMA_ZUMBADOR:
        BTFSS   BANDERAS,ALARMA         ; alarma activa? salta el GOTO
        GOTO    ZUMBADOR_APAGADO
        BTFSS   CUENTA_TICKS,1          ; fase de encendido (bit 1 = 1)? salta el GOTO
        GOTO    ZUMBADOR_APAGADO
        BSF     ZUMBADOR                ; RC0 = 1: suena
        RETURN
ZUMBADOR_APAGADO:
        BCF     ZUMBADOR                ; RC0 = 0: silencio
        RETURN

;==============================================================================
;  Retardo_20us: 20 us exactos contando el CALL y el RETURN.
;    CALL (2) + MOVLW (1) + MOVWF (1) + lazo de 5 vueltas: 4 x 3 + 2 = 14
;    + RETURN (2) = 20 ciclos = 20 us
;==============================================================================
Retardo_20us:
        MOVLW   D'5'
        MOVWF   CONT_US
R20_LAZO:
        DECFSZ  CONT_US,F
        GOTO    R20_LAZO
        RETURN

        END
