;===============================================================================
; UNIVERSIDAD PEDAGOGICA Y TECNOLOGICA DE COLOMBIA - ELECTRONICA DIGITAL II
; Laboratorio 4: Monitor de Bateria para un Sistema Fotovoltaico Aislado
; Microcontrolador: PIC16F877A | Cristal: 4 MHz | Ensamblador: MPASM (absoluto)
; SEMILLA (S) = 64
;===============================================================================
; Asignacion de pines (Tabla 2):
;   RA0/AN0       : Entrada analogica del divisor resistivo (22k / 10k)
;   RC0           : Zumbador activo 5V (via transistor 2N2222)
;   RC1           : Rele de carga 5V (via transistor 2N2222 + diodo 1N4007)
;   RC6/TX        : Transmision USART hacia RX del conversor USB-serial
;   RC7/RX        : Recepcion USART desde TX del conversor USB-serial
;   RD2=RS, RD3=E, RD4..RD7=D4..D7 : LCD 16x2 en modo de 4 bits (RW a GND)
;   RE0           : LED verde   (CARGADA)
;   RE1           : LED amarillo (NORMAL)
;   RE2           : LED rojo    (BAJA o CRITICA)
;===============================================================================

        LIST    P=16F877A
        #include <p16f877a.inc>
        errorlevel -302             ; Suprime aviso informativo de banco

        __CONFIG _CP_OFF & _DEBUG_OFF & _WRT_OFF & _CPD_OFF & _LVP_OFF & _BOREN_ON & _PWRTE_ON & _WDT_OFF & _XT_OSC

;-------------------------------------------------------------------------------
; Parametros del grupo (SEMILLA = 64) y calibracion
;-------------------------------------------------------------------------------
SEMILLA     EQU     .64
K_ESCALA    EQU     .160            ; 160 nominal en simulacion; medir en montaje

; Calculo automatico de umbrales en decimas de voltio (Tabla 4)
V_DESC      EQU     .113 + (SEMILLA % .5)   ; 117 -> 11.7 V
HIST        EQU     .6 + (SEMILLA % .4)     ; 6   -> 0.6 V
V_RECON     EQU     V_DESC + HIST           ; 123 -> 12.3 V
V_CRIT      EQU     V_DESC + .2             ; 119 -> 11.9 V
V_BAJA      EQU     .121 + (SEMILLA % .3)   ; 122 -> 12.2 V
V_CARG      EQU     .125 + (SEMILLA % .4)   ; 125 -> 12.5 V
N_CONF      EQU     .3 + (SEMILLA % .3)     ; 4 s
VEL_SEL     EQU     (SEMILLA % .4)          ; 0 -> 2400 bit/s

IF VEL_SEL == .0
SPBRG_VAL   EQU     .103            ; 2400 bit/s (error +0.16%)
ENDIF
IF VEL_SEL == .1
SPBRG_VAL   EQU     .51             ; 4800 bit/s (error +0.16%)
ENDIF
IF VEL_SEL == .2
SPBRG_VAL   EQU     .25             ; 9600 bit/s (error +0.16%)
ENDIF
IF VEL_SEL == .3
SPBRG_VAL   EQU     .12             ; 19200 bit/s (error +0.16%)
ENDIF

; Constantes de temporizacion y conversion
RECARGA_T1  EQU     .3036           ; 65536 - 62500 = 0x0BDC (0.5 s con 1:8)
OFFSET_CONV EQU     (K_ESCALA / .2) + .128  ; Termino de redondeo (208 para K=160)

; Estados de la bateria
EST_CARGADA EQU     .0
EST_NORMAL  EQU     .1
EST_BAJA    EQU     .2
EST_CRITICA EQU     .3

; Bits del registro BANDERAS
F_MEDIO     EQU     .0              ; Se activa cada 0.5 s en la ISR
F_FASE      EQU     .1              ; Alterna 0 <-> 1 cada 0.5 s
F_SEGUNDO   EQU     .2              ; Se activa cuando F_FASE vuelve a 0 (1.0 s)

; Pines de control del LCD en PORTD
LCD_RS      EQU     .2              ; RD2
LCD_E       EQU     .3              ; RD3

;-------------------------------------------------------------------------------
; Variables en RAM comun (0x70-0x7F): visibles desde todos los bancos (ISR)
;-------------------------------------------------------------------------------
        CBLOCK  0x70
        W_TEMP
        STATUS_TEMP
        PCLATH_TEMP
        ENDC

;-------------------------------------------------------------------------------
; Variables en RAM del Banco 0 (0x20-0x6F)
;-------------------------------------------------------------------------------
        CBLOCK  0x20
        BANDERAS                    ; Banderas de tiempo (F_MEDIO, F_FASE, F_SEGUNDO)

        ; Medida ADC y escalado
        ADC_CNT                     ; Contador de 8 muestras
        SUM_H                       ; Suma de 8 muestras (16 bits)
        SUM_L
        N_PROM                      ; Promedio redondeado (0..255)
        MULT_A                      ; Multiplicando (K_ESCALA)
        MULT_B                      ; Multiplicador (N_PROM)
        MUL_CNT
        PROD_H                      ; Producto de 16 bits
        PROD_L
        V_DEC                       ; Tension medida en decimas de voltio (0..255)

        ; Logica de estado y control de carga
        EST_BAT                     ; 0=CARGADA, 1=NORMAL, 2=BAJA, 3=CRITICA
        CARGA_ON                    ; 0=DESCONECTADA, 1=CONECTADA
        CNT_CONF                    ; Contador de lecturas seguidas < V_DESC
        DESCONEX                    ; Contador de desconexiones (0..255)

        ; Contador de tiempo desde el encendido (16 bits)
        TS_H
        TS_L

        ; Conversion binario 16 bits -> 5 digitos decimales
        BIN_H
        BIN_L
        K_H
        K_L
        TMP_L
        DIG_CNT
        DIG4                        ; Decenas de millar
        DIG3                        ; Millares
        DIG2                        ; Centenas
        DIG1                        ; Decenas
        DIG0                        ; Unidades

        ; Punteros de tablas, LCD, USART y retardos
        STR_H
        STR_L
        LCD_TMP
        LCD_NIB
        LCD_PORT_SHADOW
        DLY_MS
        DLY_US
        ENDC

;-------------------------------------------------------------------------------
; Macro para cargar direccion de 16 bits de una cadena DT en STR_H:STR_L
;-------------------------------------------------------------------------------
CARGAR_STR MACRO etiqueta
        movlw   HIGH etiqueta
        movwf   STR_H
        movlw   LOW etiqueta
        movwf   STR_L
        ENDM

;===============================================================================
; Vectores de Reset e Interrupcion
;===============================================================================
        ORG     0x0000
        goto    INICIO

        ORG     0x0004
ISR
        ; 1. Guardar contexto (W, STATUS y PCLATH)
        movwf   W_TEMP
        swapf   STATUS, W
        clrf    STATUS              ; Selecciona Banco 0
        movwf   STATUS_TEMP
        movf    PCLATH, W
        movwf   PCLATH_TEMP
        clrf    PCLATH              ; Pagina 0

        ; 2. Comprobar desbordamiento de Timer1 (cada 0.5 s)
        btfss   PIR1, TMR1IF
        goto    ISR_SALIR

        ; 3. Borrar bandera y recargar Timer1 (0x0BDC)
        bcf     PIR1, TMR1IF
        movlw   HIGH RECARGA_T1
        movwf   TMR1H
        movlw   LOW RECARGA_T1
        movwf   TMR1L

        ; 4. Levantar banderas de tiempo (trabajo minimo en la ISR)
        bsf     BANDERAS, F_MEDIO
        movlw   (1 << F_FASE)
        xorwf   BANDERAS, F         ; Alternar bit F_FASE
        btfss   BANDERAS, F_FASE    ; Si F_FASE volvio a 0 -> paso 1.0 s
        bsf     BANDERAS, F_SEGUNDO

ISR_SALIR
        ; 5. Restaurar contexto en orden inverso
        movf    PCLATH_TEMP, W
        movwf   PCLATH
        swapf   STATUS_TEMP, W
        movwf   STATUS
        swapf   W_TEMP, F
        swapf   W_TEMP, W
        retfie

;===============================================================================
; Configuracion inicial e inicio del sistema
;===============================================================================
INICIO
        ; --- Configuracion en Banco 1 ---
        BANKSEL TRISA
        movlw   b'00000001'         ; RA0/AN0 como entrada analogica
        movwf   TRISA
        clrf    TRISB               ; PORTB como salida (sin usar)
        movlw   b'11000000'         ; RC6/TX=1, RC7/RX=1 (exigido por USART); RC0,RC1 salidas
        movwf   TRISC
        clrf    TRISD               ; PORTD salidas (LCD 4 bits)
        clrf    TRISE               ; PORTE salidas (RE0..RE2 LEDs) y PSP desactivado

        movlw   b'00001110'         ; ADFM=0 (izq, 8 bits en ADRESH), solo AN0 analogico
        movwf   ADCON1

        ; USART: velocidad del grupo (2400 bit/s -> SPBRG=103), 8-N-1, BRGH=1
        movlw   SPBRG_VAL
        movwf   SPBRG
        movlw   b'00100100'         ; TXEN=1, SYNC=0, BRGH=1
        movwf   TXSTA

        ; Habilitar interrupcion del Timer1
        bsf     PIE1, TMR1IE

        ; --- Configuracion en Banco 0 ---
        BANKSEL PORTA
        clrf    PORTA
        clrf    PORTB
        clrf    PORTC               ; Zumbador (RC0) y rele (RC1) apagados
        clrf    PORTD
        clrf    LCD_PORT_SHADOW
        clrf    PORTE               ; LEDs apagados
        clrf    PCLATH

        ; Encender USART (transmision y recepcion)
        movlw   b'10010000'         ; SPEN=1, CREN=1
        movwf   RCSTA

        ; Encender ADC: reloj Fosc/8 (TAD=2us), canal AN0, ADON=1
        movlw   b'01000001'
        movwf   ADCON0

        ; Inicializar variables de estado
        clrf    BANDERAS
        clrf    V_DEC
        movlw   EST_CRITICA
        movwf   EST_BAT
        clrf    CARGA_ON            ; Al encender: carga DESCONECTADA (RC1=0)
        clrf    CNT_CONF
        clrf    DESCONEX
        clrf    TS_H
        clrf    TS_L

        ; Iniciar LCD y mostrar titulo mientras llega la primera medida
        call    LCD_INIT
        movlw   0x80
        call    LCD_CMD
        CARGAR_STR MSG_TIT1
        call    LCD_ENVIAR_STR
        movlw   0xC0
        call    LCD_CMD
        CARGAR_STR MSG_TIT2
        call    LCD_ENVIAR_STR

        ; Enviar cabecera CSV por USART
        CARGAR_STR MSG_CSV_HDR
        call    USART_ENVIAR_STR

        ; Configurar y arrancar Timer1 (preescalador 1:8, reloj interno Fosc/4)
        bcf     PIR1, TMR1IF
        movlw   HIGH RECARGA_T1
        movwf   TMR1H
        movlw   LOW RECARGA_T1
        movwf   TMR1L
        movlw   b'00110001'         ; T1CKPS=11 (1:8), TMR1CS=0, TMR1ON=1
        movwf   T1CON

        ; Habilitar interrupciones de perifericos y globales
        bsf     INTCON, PEIE
        bsf     INTCON, GIE

;===============================================================================
; Lazo principal (organizacion por tareas rapidas y lentas, Figura 5)
;===============================================================================
LAZO_PRINCIPAL
        clrf    PCLATH

        ; Opcional 6.6: atender consulta '?' por USART sin bloquear
        call    REVISAR_USART_CMD

        ; Esperar tick de 0.5 s (F_MEDIO = 1)
        btfss   BANDERAS, F_MEDIO
        goto    LAZO_PRINCIPAL
        bcf     BANDERAS, F_MEDIO

        ; Verificar si se cumplio 1.0 s completo (F_SEGUNDO = 1)
        btfss   BANDERAS, F_SEGUNDO
        goto    ACTUALIZAR_ZUMBADOR

        ; --- Tareas rapidas de cada segundo (primero, para no atrasar zumbador) ---
        call    MEDIR_Y_CONVERTIR   ; 8 muestras ADC -> promedio -> V_DEC
        call    CLASIFICAR_BATERIA  ; Actualiza EST_BAT y LEDs RE0..RE2
        call    CONTROLAR_CARGA     ; Confirmacion N_CONF e histeresis en RC1

        ; Incrementar contador de segundos de 16 bits (t + 1)
        incf    TS_L, F
        btfsc   STATUS, Z
        incf    TS_H, F

ACTUALIZAR_ZUMBADOR
        ; Zumbador (RC0): encendido SOLO si CRITICA y F_FASE == 0 (1 Hz, 50% duty)
        movf    EST_BAT, W
        xorlw   EST_CRITICA
        btfss   STATUS, Z
        goto    ZUMB_OFF
        btfsc   BANDERAS, F_FASE
        goto    ZUMB_OFF
        bsf     PORTC, 0            ; Encender zumbador
        goto    CHK_TAREAS_LENTAS
ZUMB_OFF
        bcf     PORTC, 0            ; Apagar zumbador

CHK_TAREAS_LENTAS
        ; --- Tareas lentas al final de cada segundo ---
        btfss   BANDERAS, F_SEGUNDO
        goto    LAZO_PRINCIPAL

        call    ACTUALIZAR_LCD      ; Actualiza 32 caracteres del LCD
        call    ENVIAR_LINEA_CSV    ; Envia linea CSV por USART
        bcf     BANDERAS, F_SEGUNDO ; Listo hasta el proximo segundo

        goto    LAZO_PRINCIPAL

;===============================================================================
; Medida (8 conversiones AN0) y escalado entero a decimas de voltio (Secc. 6.1)
;===============================================================================
MEDIR_Y_CONVERTIR
        clrf    SUM_H
        clrf    SUM_L
        movlw   .8
        movwf   ADC_CNT

ADC_BUCLE
        call    RETARDO_20US        ; Tiempo de adquisicion (~25 us > 20 us)
        bsf     ADCON0, GO_DONE     ; Iniciar conversion
ADC_ESPERA
        btfsc   ADCON0, GO_DONE     ; Esperar fin de conversion
        goto    ADC_ESPERA

        movf    ADRESH, W           ; 8 bits altos (ADFM = 0)
        addwf   SUM_L, F
        btfsc   STATUS, C
        incf    SUM_H, F

        decfsz  ADC_CNT, F
        goto    ADC_BUCLE

        ; Promedio con redondeo: N = (suma + 4) / 8
        movlw   .4
        addwf   SUM_L, F
        btfsc   STATUS, C
        incf    SUM_H, F

        bcf     STATUS, C           ; Dividir entre 8 (3 desplazamientos derecha)
        rrf     SUM_H, F
        rrf     SUM_L, F
        bcf     STATUS, C
        rrf     SUM_H, F
        rrf     SUM_L, F
        bcf     STATUS, C
        rrf     SUM_H, F
        rrf     SUM_L, F

        movf    SUM_L, W
        movwf   N_PROM              ; N en 0..255

        ; Multiplicacion 8x8 bits: PROD_H:PROD_L = N_PROM * K_ESCALA
        movlw   K_ESCALA
        movwf   MULT_A
        movf    N_PROM, W
        movwf   MULT_B
        clrf    PROD_H
        clrf    PROD_L
        movlw   .8
        movwf   MUL_CNT

MUL_BUCLE
        bcf     STATUS, C
        rrf     MULT_B, F           ; Bit LSB de N_PROM -> C
        btfss   STATUS, C
        goto    MUL_DESPLAZAR
        movf    MULT_A, W
        addwf   PROD_H, F           ; Suma K_ESCALA; acarreo queda en C
MUL_DESPLAZAR
        rrf     PROD_H, F           ; Desplaza producto 16 bits a la derecha
        rrf     PROD_L, F
        decfsz  MUL_CNT, F
        goto    MUL_BUCLE

        ; Sumar OFFSET_CONV = K_ESCALA/2 + 128 para redondear
        movlw   LOW OFFSET_CONV
        addwf   PROD_L, F
        btfsc   STATUS, C
        incf    PROD_H, F
        movlw   HIGH OFFSET_CONV
        addwf   PROD_H, F

        ; Dividir entre 256 equivale a tomar el byte alto PROD_H
        movf    PROD_H, W
        movwf   V_DEC               ; Tension en decimas de voltio
        return

;===============================================================================
; Clasificacion en 4 estados y control de LEDs en PORTE (Tabla 5)
;===============================================================================
CLASIFICAR_BATERIA
        clrf    PORTE               ; Apagar los 3 LEDs antes de encender uno

        ; 1. V >= V_CARG (12.5 V) -> CARGADA (LED verde RE0)
        movlw   V_CARG
        subwf   V_DEC, W            ; C=1 si V_DEC >= V_CARG
        btfsc   STATUS, C
        goto    SET_CARGADA

        ; 2. V_BAJA <= V < V_CARG (12.2 V .. 12.4 V) -> NORMAL (LED amarillo RE1)
        movlw   V_BAJA
        subwf   V_DEC, W            ; C=1 si V_DEC >= V_BAJA
        btfsc   STATUS, C
        goto    SET_NORMAL

        ; 3. V_CRIT <= V < V_BAJA (11.9 V .. 12.1 V) -> BAJA (LED rojo RE2)
        movlw   V_CRIT
        subwf   V_DEC, W            ; C=1 si V_DEC >= V_CRIT
        btfsc   STATUS, C
        goto    SET_BAJA

        ; 4. V < V_CRIT (< 11.9 V) -> CRITICA (LED rojo RE2 + zumbador 1 Hz)
        movlw   EST_CRITICA
        movwf   EST_BAT
        bsf     PORTE, 2
        return

SET_CARGADA
        movlw   EST_CARGADA
        movwf   EST_BAT
        bsf     PORTE, 0
        return

SET_NORMAL
        movlw   EST_NORMAL
        movwf   EST_BAT
        bsf     PORTE, 1
        return

SET_BAJA
        movlw   EST_BAJA
        movwf   EST_BAT
        bsf     PORTE, 2
        return

;===============================================================================
; Control de la carga con confirmacion N_CONF e histeresis (Secc. 6.3, Fig. 4)
;===============================================================================
CONTROLAR_CARGA
        btfsc   CARGA_ON, 0
        goto    CARGA_ESTABA_ON

CARGA_ESTABA_OFF
        ; Reconectar con la primera lectura V >= V_RECON (12.3 V)
        movlw   V_RECON
        subwf   V_DEC, W            ; C=1 si V_DEC >= V_RECON
        btfss   STATUS, C
        return
        movlw   .1
        movwf   CARGA_ON
        bsf     PORTC, 1            ; Energizar rele de carga (RC1 = 1)
        clrf    CNT_CONF
        return

CARGA_ESTABA_ON
        ; Verificar si V < V_DESC (11.7 V)
        movlw   V_DESC
        subwf   V_DEC, W            ; C=0 si V_DEC < V_DESC; C=1 si V_DEC >= V_DESC
        btfss   STATUS, C
        goto    LECTURA_BAJA_DESC

        ; Lectura >= V_DESC: reiniciar contador de confirmacion
        clrf    CNT_CONF
        return

LECTURA_BAJA_DESC
        incf    CNT_CONF, F
        movlw   N_CONF
        subwf   CNT_CONF, W         ; C=1 si CNT_CONF >= N_CONF (4 s)
        btfss   STATUS, C
        return

        ; Confirmado durante N_CONF segundos: desconectar carga y contar evento
        clrf    CARGA_ON
        bcf     PORTC, 1            ; Desenergizar rele (RC1 = 0)
        clrf    CNT_CONF

        movf    DESCONEX, W
        xorlw   .255                ; No pasar de 255
        btfss   STATUS, Z
        incf    DESCONEX, F
        return

;===============================================================================
; Actualizacion del LCD 16x2 (Tabla 6)
; Linea 1: "BATERIA: 12.6 V " o "BATERIA:  9.8 V "
; Linea 2: "NORMAL  CARGA:SI" / "CRITICA CARGA:NO"
;===============================================================================
ACTUALIZAR_LCD
        ; --- Linea 1 ---
        movlw   0x80
        call    LCD_CMD
        CARGAR_STR MSG_BAT_PRE      ; "BATERIA: " (9 chars)
        call    LCD_ENVIAR_STR

        movf    V_DEC, W
        movwf   BIN_L
        clrf    BIN_H
        call    BIN16_A_DEC         ; DIG2=decenas de V, DIG1=unidades V, DIG0=decimas

        ; Si tension < 10.0 V (DIG2 == 0), imprimir espacio en lugar de '0'
        movf    DIG2, F
        btfss   STATUS, Z
        goto    LCD_DECENA_NUM
        movlw   ' '
        goto    LCD_TX_DECENA
LCD_DECENA_NUM
        movf    DIG2, W
        addlw   '0'
LCD_TX_DECENA
        call    LCD_DATO            ; Char 10

        movf    DIG1, W
        addlw   '0'
        call    LCD_DATO            ; Char 11
        movlw   '.'
        call    LCD_DATO            ; Char 12
        movf    DIG0, W
        addlw   '0'
        call    LCD_DATO            ; Char 13
        CARGAR_STR MSG_BAT_SUF      ; " V " (chars 14, 15, 16)
        call    LCD_ENVIAR_STR

        ; --- Linea 2 ---
        movlw   0xC0
        call    LCD_CMD

        movf    EST_BAT, W
        xorlw   EST_CARGADA
        btfsc   STATUS, Z
        goto    LCD_ST_CARG
        movf    EST_BAT, W
        xorlw   EST_NORMAL
        btfsc   STATUS, Z
        goto    LCD_ST_NORM
        movf    EST_BAT, W
        xorlw   EST_BAJA
        btfsc   STATUS, Z
        goto    LCD_ST_BAJA
        CARGAR_STR MSG_LCD_CRIT     ; "CRITICA " (8 chars)
        goto    LCD_ST_ENVIAR
LCD_ST_CARG
        CARGAR_STR MSG_LCD_CARG     ; "CARGADA " (8 chars)
        goto    LCD_ST_ENVIAR
LCD_ST_NORM
        CARGAR_STR MSG_LCD_NORM     ; "NORMAL  " (8 chars)
        goto    LCD_ST_ENVIAR
LCD_ST_BAJA
        CARGAR_STR MSG_LCD_BAJA     ; "BAJA    " (8 chars)
LCD_ST_ENVIAR
        call    LCD_ENVIAR_STR

        CARGAR_STR MSG_LCD_CRG      ; "CARGA:" (6 chars)
        call    LCD_ENVIAR_STR

        btfss   CARGA_ON, 0
        goto    LCD_CARGA_NO
        CARGAR_STR MSG_SI           ; "SI" (2 chars -> total 16)
        goto    LCD_ENVIAR_STR
LCD_CARGA_NO
        CARGAR_STR MSG_NO           ; "NO" (2 chars -> total 16)
        goto    LCD_ENVIAR_STR

;===============================================================================
; Envio de linea CSV por USART cada segundo (Tabla 7)
; Formato: "00001,12.9,CARGADA,SI,000\r\n"
;===============================================================================
ENVIAR_LINEA_CSV
        ; 1. t_s (5 digitos con ceros a la izquierda)
        movf    TS_H, W
        movwf   BIN_H
        movf    TS_L, W
        movwf   BIN_L
        call    BIN16_A_DEC
        call    USART_TX_5DIG

        movlw   ','
        call    USART_TX_BYTE

        ; 2. V_bat (sin espacios: 12.6 o 9.8)
        movf    V_DEC, W
        movwf   BIN_L
        clrf    BIN_H
        call    BIN16_A_DEC
        movf    DIG2, F
        btfsc   STATUS, Z
        goto    CSV_V_UNID
        movf    DIG2, W
        addlw   '0'
        call    USART_TX_BYTE
CSV_V_UNID
        movf    DIG1, W
        addlw   '0'
        call    USART_TX_BYTE
        movlw   '.'
        call    USART_TX_BYTE
        movf    DIG0, W
        addlw   '0'
        call    USART_TX_BYTE

        movlw   ','
        call    USART_TX_BYTE

        ; 3. estado (sin espacios de relleno)
        movf    EST_BAT, W
        xorlw   EST_CARGADA
        btfsc   STATUS, Z
        goto    CSV_ST_CARG
        movf    EST_BAT, W
        xorlw   EST_NORMAL
        btfsc   STATUS, Z
        goto    CSV_ST_NORM
        movf    EST_BAT, W
        xorlw   EST_BAJA
        btfsc   STATUS, Z
        goto    CSV_ST_BAJA
        CARGAR_STR MSG_CSV_CRIT
        goto    CSV_ST_TX
CSV_ST_CARG
        CARGAR_STR MSG_CSV_CARG
        goto    CSV_ST_TX
CSV_ST_NORM
        CARGAR_STR MSG_CSV_NORM
        goto    CSV_ST_TX
CSV_ST_BAJA
        CARGAR_STR MSG_CSV_BAJA
CSV_ST_TX
        call    USART_ENVIAR_STR

        movlw   ','
        call    USART_TX_BYTE

        ; 4. carga (SI o NO)
        btfss   CARGA_ON, 0
        goto    CSV_CRG_NO
        CARGAR_STR MSG_SI
        goto    CSV_CRG_TX
CSV_CRG_NO
        CARGAR_STR MSG_NO
CSV_CRG_TX
        call    USART_ENVIAR_STR

        movlw   ','
        call    USART_TX_BYTE

        ; 5. desconexiones (3 digitos con ceros a la izquierda) + \r\n
        movf    DESCONEX, W
        movwf   BIN_L
        clrf    BIN_H
        call    BIN16_A_DEC
        call    USART_TX_3DIG

        CARGAR_STR MSG_CRLF
        goto    USART_ENVIAR_STR

;===============================================================================
; Opcional 6.6: Consulta de parametros al recibir '?' por USART
; Responde: "# K=160 DESC=11.7 RECON=12.3 CRIT=11.9 BAJA=12.2 CARG=12.5 NCONF=4\r\n"
;===============================================================================
REVISAR_USART_CMD
        ; Verificar y limpiar error de desbordamiento OERR (apartado 14.5)
        btfss   RCSTA, OERR
        goto    CHK_RX_DATO
        bcf     RCSTA, CREN
        bsf     RCSTA, CREN
CHK_RX_DATO
        btfss   PIR1, RCIF
        return
        movf    RCREG, W
        xorlw   '?'
        btfss   STATUS, Z
        return

        ; Enviar linea con K_ESCALA y los seis umbrales configurados
        CARGAR_STR MSG_Q_K          ; "# K="
        call    USART_ENVIAR_STR
        movlw   K_ESCALA
        movwf   BIN_L
        clrf    BIN_H
        call    BIN16_A_DEC
        call    USART_TX_3DIG

        CARGAR_STR MSG_Q_DESC       ; " DESC="
        call    USART_ENVIAR_STR
        movlw   V_DESC
        call    USART_TX_VOLT

        CARGAR_STR MSG_Q_RECON      ; " RECON="
        call    USART_ENVIAR_STR
        movlw   V_RECON
        call    USART_TX_VOLT

        CARGAR_STR MSG_Q_CRIT       ; " CRIT="
        call    USART_ENVIAR_STR
        movlw   V_CRIT
        call    USART_TX_VOLT

        CARGAR_STR MSG_Q_BAJA       ; " BAJA="
        call    USART_ENVIAR_STR
        movlw   V_BAJA
        call    USART_TX_VOLT

        CARGAR_STR MSG_Q_CARG       ; " CARG="
        call    USART_ENVIAR_STR
        movlw   V_CARG
        call    USART_TX_VOLT

        CARGAR_STR MSG_Q_NCONF      ; " NCONF="
        call    USART_ENVIAR_STR
        movlw   N_CONF + '0'
        call    USART_TX_BYTE

        CARGAR_STR MSG_CRLF
        goto    USART_ENVIAR_STR

; Imprime W (en decimas de voltio, ej. 117) como "11.7" por USART
USART_TX_VOLT
        movwf   BIN_L
        clrf    BIN_H
        call    BIN16_A_DEC
        movf    DIG2, W
        addlw   '0'
        call    USART_TX_BYTE
        movf    DIG1, W
        addlw   '0'
        call    USART_TX_BYTE
        movlw   '.'
        call    USART_TX_BYTE
        movf    DIG0, W
        addlw   '0'
        goto    USART_TX_BYTE

;===============================================================================
; Conversion binario 16 bits (BIN_H:BIN_L) -> 5 digitos decimales (DIG4..DIG0)
;===============================================================================
BIN16_A_DEC
        movlw   0x27                ; 10000 = 0x2710
        movwf   K_H
        movlw   0x10
        movwf   K_L
        call    CONTAR_POT10
        movwf   DIG4

        movlw   0x03                ; 1000 = 0x03E8
        movwf   K_H
        movlw   0xE8
        movwf   K_L
        call    CONTAR_POT10
        movwf   DIG3

        clrf    K_H                 ; 100 = 0x0064
        movlw   0x64
        movwf   K_L
        call    CONTAR_POT10
        movwf   DIG2

        clrf    K_H                 ; 10 = 0x000A
        movlw   0x0A
        movwf   K_L
        call    CONTAR_POT10
        movwf   DIG1

        movf    BIN_L, W            ; Unidades
        movwf   DIG0
        return

CONTAR_POT10
        clrf    DIG_CNT
CP10_LAZO
        movf    K_L, W
        subwf   BIN_L, W            ; W = BIN_L - K_L (C=0 si hubo prestamo)
        movwf   TMP_L
        movf    K_H, W
        btfss   STATUS, C
        addlw   .1
        subwf   BIN_H, W            ; W = BIN_H - (K_H + prestamo)
        btfss   STATUS, C           ; C=1 si BIN >= K
        goto    CP10_FIN
        movwf   BIN_H
        movf    TMP_L, W
        movwf   BIN_L
        incf    DIG_CNT, F
        goto    CP10_LAZO
CP10_FIN
        movf    DIG_CNT, W
        return

USART_TX_5DIG
        movf    DIG4, W
        addlw   '0'
        call    USART_TX_BYTE
        movf    DIG3, W
        addlw   '0'
        call    USART_TX_BYTE
USART_TX_3DIG
        movf    DIG2, W
        addlw   '0'
        call    USART_TX_BYTE
        movf    DIG1, W
        addlw   '0'
        call    USART_TX_BYTE
        movf    DIG0, W
        addlw   '0'
        goto    USART_TX_BYTE

;===============================================================================
; Controlador del LCD 16x2 en modo de 4 bits (RD2=RS, RD3=E, RD4..RD7=D4..D7)
;===============================================================================
LCD_INIT
        clrf    LCD_PORT_SHADOW
        clrf    PORTD
        movlw   .50                 ; Esperar > 40 ms tras encendido
        call    RETARDO_MS
        bcf     LCD_PORT_SHADOW, LCD_RS

        movlw   0x30                ; Secuencia HD44780 para pasar a 4 bits
        call    LCD_NIBBLE
        movlw   .5
        call    RETARDO_MS

        movlw   0x30
        call    LCD_NIBBLE
        movlw   .1
        call    RETARDO_MS

        movlw   0x30
        call    LCD_NIBBLE
        movlw   .1
        call    RETARDO_MS

        movlw   0x20                ; Modo 4 bits
        call    LCD_NIBBLE
        movlw   .1
        call    RETARDO_MS

        movlw   0x28                ; 4 bits, 2 lineas, caracteres 5x8
        call    LCD_CMD
        movlw   0x0C                ; Display encendido, cursor oculto
        call    LCD_CMD
        movlw   0x06                ; Cursor avanza a la derecha
        call    LCD_CMD
        movlw   0x01                ; Borrar display
        call    LCD_CMD
        movlw   .5                  ; Clear requiere > 1.52 ms
        call    RETARDO_MS
        return

LCD_CMD
        movwf   LCD_TMP
        bcf     LCD_PORT_SHADOW, LCD_RS     ; RS = 0 (instruccion)
        goto    LCD_ENVIAR_BYTE

LCD_DATO
        movwf   LCD_TMP
        bsf     LCD_PORT_SHADOW, LCD_RS     ; RS = 1 (caracter)

LCD_ENVIAR_BYTE
        movf    LCD_TMP, W          ; Nibble alto primero
        call    LCD_NIBBLE
        swapf   LCD_TMP, W          ; Nibble bajo despues
        call    LCD_NIBBLE
        call    RETARDO_60US        ; > 37 us
        return

LCD_NIBBLE
        andlw   0xF0                ; Conservar D7..D4
        movwf   LCD_NIB
        movf    LCD_PORT_SHADOW, W
        andlw   0x0F                ; Conservar RS y bits bajos
        iorwf   LCD_NIB, W
        movwf   LCD_PORT_SHADOW
        movwf   PORTD
        bsf     LCD_PORT_SHADOW, LCD_E
        movf    LCD_PORT_SHADOW, W
        movwf   PORTD               ; Flanco de subida en E
        nop
        nop
        nop
        bcf     LCD_PORT_SHADOW, LCD_E
        movf    LCD_PORT_SHADOW, W
        movwf   PORTD               ; Flanco de bajada en E valida el nibble
        nop
        nop
        return

LCD_ENVIAR_STR
        call    LEER_CHAR
        clrf    PCLATH
        iorlw   .0
        btfsc   STATUS, Z
        return
        call    LCD_DATO
        incf    STR_L, F
        btfsc   STATUS, Z
        incf    STR_H, F
        goto    LCD_ENVIAR_STR

;===============================================================================
; Subrutinas USART y lectura segura de tablas DT (con PCLATH)
;===============================================================================
USART_TX_BYTE
        btfss   PIR1, TXIF
        goto    USART_TX_BYTE
        movwf   TXREG
        return

USART_ENVIAR_STR
        call    LEER_CHAR
        clrf    PCLATH
        iorlw   .0
        btfsc   STATUS, Z
        return
        call    USART_TX_BYTE
        incf    STR_L, F
        btfsc   STATUS, Z
        incf    STR_H, F
        goto    USART_ENVIAR_STR

LEER_CHAR
        movf    STR_H, W
        movwf   PCLATH
        movf    STR_L, W
        movwf   PCL                 ; Salto calculado a tabla DT (RETLW)

;===============================================================================
; Retardos cortos calibrados a 4 MHz (1 ciclo = 1 us)
;===============================================================================
RETARDO_MS                          ; Espera W milisegundos (1..255)
        movwf   DLY_MS
RM_EXT
        movlw   .249
        movwf   DLY_US
RM_INT
        nop
        decfsz  DLY_US, F
        goto    RM_INT
        decfsz  DLY_MS, F
        goto    RM_EXT
        return

RETARDO_60US                        ; ~60 us para comandos/datos del LCD
        movlw   .18
        movwf   DLY_US
R60_LAZO
        decfsz  DLY_US, F
        goto    R60_LAZO
        return

RETARDO_20US                        ; ~25 us para adquisicion del ADC
        movlw   .7
        movwf   DLY_US
R20_LAZO
        decfsz  DLY_US, F
        goto    R20_LAZO
        return

;===============================================================================
; Tablas de cadenas de texto (DT terminadas en 0) alineadas a frontera de 256B
;===============================================================================
        ORG     0x0500

MSG_TIT1        DT "MONITOR BATERIA ", 0
MSG_TIT2        DT "UPTC S=64  12V  ", 0

MSG_BAT_PRE     DT "BATERIA: ", 0
MSG_BAT_SUF     DT " V ", 0
MSG_LCD_CARG    DT "CARGADA ", 0
MSG_LCD_NORM    DT "NORMAL  ", 0
MSG_LCD_BAJA    DT "BAJA    ", 0
MSG_LCD_CRIT    DT "CRITICA ", 0
MSG_LCD_CRG     DT "CARGA:", 0
MSG_SI          DT "SI", 0
MSG_NO          DT "NO", 0

MSG_CSV_HDR     DT "t_s,V_bat,estado,carga,desconexiones", 0x0D, 0x0A, 0
MSG_CSV_CARG    DT "CARGADA", 0
MSG_CSV_NORM    DT "NORMAL", 0
MSG_CSV_BAJA    DT "BAJA", 0
MSG_CSV_CRIT    DT "CRITICA", 0
MSG_CRLF        DT 0x0D, 0x0A, 0

MSG_Q_K         DT "# K=", 0
MSG_Q_DESC      DT " DESC=", 0
MSG_Q_RECON     DT " RECON=", 0
MSG_Q_CRIT      DT " CRIT=", 0
MSG_Q_BAJA      DT " BAJA=", 0
MSG_Q_CARG      DT " CARG=", 0
MSG_Q_NCONF     DT " NCONF=", 0

        END