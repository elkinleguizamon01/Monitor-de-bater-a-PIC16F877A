;==============================================================================
;  EJEMPLO B - USART: TERMINAL DE COMANDOS POR EL PUERTO SERIE
;  Electronica Digital II - Programa de Ingenieria Electronica - UPTC Tunja
;------------------------------------------------------------------------------
;  Microcontrolador : PIC16F877A
;  Reloj            : cristal externo de 4 MHz (oscilador en modo XT)
;  Ensamblador      : MPASM v5.87 (incluido en MPLAB X IDE v5.35)
;  Simulacion       : Proteus 8 Professional, con el VIRTUAL TERMINAL
;  Comunicacion     : 9600 bit/s, 8 bits de datos, sin paridad, 1 bit de
;                     parada (se abrevia "9600 8N1")
;==============================================================================
;
;  QUE HACE ESTE PROGRAMA
;  ----------------------
;  1. Al arrancar envia al computador (VIRTUAL TERMINAL en Proteus) un
;     titulo, la lista de comandos y el indicador "> ".
;  2. Despues espera caracteres que lleguen del computador. Cada caracter
;     recibido se devuelve (eco) para que se vea lo que se escribio, se
;     cuenta, y se cambia el estado del LED "RX" (RB1), que asi parpadea.
;  3. Comandos:
;        1      enciende el LED "SALIDA" (RB0) y responde LED ENCENDIDO
;        0      apaga el LED "SALIDA" y responde LED APAGADO
;        E o e  responde con el estado:  LED=SI  CARACTERES=007
;               (CARACTERES: cuantos caracteres ha recibido, 3 digitos con
;               ceros a la izquierda; despues de 255 vuelve a 000)
;        otro   responde COMANDO NO VALIDO
;     Las teclas ENTER (retorno de carro, 0x0D) y salto de linea (0x0A) se
;     ignoran sin responder.
;  4. Atiende los dos errores del receptor: desbordamiento (OERR) y error
;     de trama (FERR), explicados mas abajo.
;
;  CONEXIONES
;  ----------
;   Pin del PIC          Va a
;   RC6/TX (pin 25) -->  RXD del VIRTUAL TERMINAL (o RX del conversor USB-serial)
;   RC7/RX (pin 26) <--  TXD del VIRTUAL TERMINAL (o TX del conversor USB-serial)
;   RB0    (pin 33) -->  resistencia de 330 ohm -> LED verde "SALIDA" -> GND
;   RB1    (pin 34) -->  resistencia de 330 ohm -> LED amarillo "RX"   -> GND
;   OSC1 (pin 13) y OSC2 (pin 14): cristal de 4 MHz, cada pin con 22 pF a GND
;   MCLR (pin 1): resistencia de 10 k a +5 V y pulsador de reinicio a GND
;  La salida de uno siempre va a la entrada del otro: TX con RX y RX con TX.
;  Unir TX con TX no funciona.
;
;  EL TIEMPO EN EL PIC CON UN CRISTAL DE 4 MHz
;  -------------------------------------------
;  Fosc = 4 MHz. Cada instruccion tarda 4 periodos del reloj = 1 us
;  (las de salto, 2 us).
;
;  COMO ES UNA TRAMA SERIE ASINCRONA (8N1)
;  ---------------------------------------
;  La linea en reposo esta en 1. Cada caracter se envia asi:
;     bit de inicio (0) | 8 bits de datos, primero el bit 0 | bit de parada (1)
;  Son 10 bits por caracter. A 9600 bit/s cada bit dura 1/9600 = 104,2 us
;  y un caracter completo 10 x 104,2 us = 1,04 ms. Los dos extremos deben
;  usar la misma velocidad; si no, se reciben caracteres extranos.
;
;  LA USART DEL PIC16F877A: REGISTROS USADOS
;  -----------------------------------------
;  SPBRG (banco 1) - Generador de velocidad (baud rate). Con BRGH = 1:
;        velocidad = Fosc / (16 x (SPBRG + 1))
;        despejando:  SPBRG = Fosc / (16 x velocidad) - 1
;        Para 9600:   SPBRG = 4 000 000 / (16 x 9600) - 1 = 25,04 -> 25
;        Velocidad real = 4 000 000 / (16 x 26) = 9615 bit/s
;        Error = (9615 - 9600) / 9600 = +0,16 %   (se acepta hasta ~2 %)
;        (Con BRGH = 0 la formula usa 64 en lugar de 16.)
;
;  TXSTA (banco 1) - Control del transmisor.     Valor usado: b'00100100'
;        bit 7 CSRC : solo importa en modo sincrono            -> 0
;        bit 6 TX9  : 1 = transmite 9 bits, 0 = 8 bits         -> 0
;        bit 5 TXEN : 1 = transmisor habilitado                -> 1
;        bit 4 SYNC : 0 = modo asincrono (el de este ejemplo)  -> 0
;        bit 3      : no implementado                          -> 0
;        bit 2 BRGH : 1 = alta velocidad (formula con 16)      -> 1
;        bit 1 TRMT : (solo lectura) 1 = registro de desplazamiento vacio
;        bit 0 TX9D : noveno bit (no se usa)                   -> 0
;
;  RCSTA (banco 0) - Control del receptor.       Valor usado: b'10010000'
;        bit 7 SPEN : 1 = enciende el puerto serie: RC7 y RC6 pasan a ser
;                     RX y TX de la USART                      -> 1
;        bit 6 RX9  : 1 = recibe 9 bits, 0 = 8 bits            -> 0
;        bit 5 SREN : solo modo sincrono                       -> 0
;        bit 4 CREN : 1 = recepcion continua habilitada        -> 1
;        bit 3 ADDEN: deteccion de direccion (solo con 9 bits) -> 0
;        bit 2 FERR : (solo lectura) 1 = error de trama: el bit de parada
;                     del caracter llego en 0
;        bit 1 OERR : (solo lectura) 1 = desbordamiento: llego un tercer
;                     caracter sin que se leyeran los dos anteriores
;        bit 0 RX9D : noveno bit recibido (no se usa)
;
;  TXREG (banco 0) - Se escribe el caracter que se quiere enviar.
;  RCREG (banco 0) - Se lee el caracter que llego. Leerlo lo saca de la
;                    memoria de recepcion (que guarda hasta 2 caracteres).
;
;  PIR1 (banco 0) - Banderas de los perifericos. Se usan dos bits:
;        bit 5 RCIF : 1 = hay al menos un caracter recibido en RCREG.
;                     Se pone en 0 sola al leer RCREG (si ya no hay mas).
;        bit 4 TXIF : 1 = TXREG esta libre y se puede escribir otro
;                     caracter. Se pone en 0 al escribir TXREG y vuelve a 1
;                     cuando el caracter pasa al registro de desplazamiento.
;                     SIEMPRE se espera TXIF = 1 antes de escribir TXREG;
;                     si no, se pierde el caracter anterior.
;
;  TRISC (banco 1) - Para usar la USART, RC6 y RC7 deben quedar AMBOS con
;        su bit TRIS en 1. La USART toma el control de los dos pines.
;
;  LOS DOS ERRORES DEL RECEPTOR
;  ----------------------------
;  * OERR (desbordamiento): si llegan caracteres y el programa no los lee,
;    al tercero el receptor se bloquea, OERR queda en 1 y ya no recibe
;    nada mas. La unica forma de desbloquearlo es apagar y volver a
;    encender la recepcion: CREN = 0 y luego CREN = 1.
;  * FERR (error de trama): indica que el caracter que esta en RCREG llego
;    mal (por ejemplo, velocidad equivocada o ruido). FERR se debe revisar
;    ANTES de leer RCREG, porque corresponde al caracter que se va a leer.
;    Se corrige leyendo RCREG y descartando ese caracter.
;
;  OTROS DETALLES
;  --------------
;  * Bancos: STATUS bits RP1:RP0 eligen el banco; BANKSEL lo hace por
;    nosotros. TRISB, TRISC, TXSTA, SPBRG y ADCON1 estan en el banco 1;
;    PORTB, RCSTA, TXREG, RCREG y PIR1 en el banco 0.
;  * TRIS: 1 = entrada, 0 = salida.
;  * Los textos estan en una tabla de RETLW (directiva DT). 0x0D es el
;    retorno de carro (CR, "\r") y 0x0A el salto de linea (LF, "\n"): la
;    pareja CR LF hace que el terminal empiece una linea nueva.
;
;==============================================================================

        LIST    P=16F877A               ; micro usado
        #INCLUDE <P16F877A.INC>         ; nombres de registros y bits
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
;  NOMBRES DE PINES Y CONSTANTES
;------------------------------------------------------------------------------
#DEFINE LED_SALIDA  PORTB,0             ; LED que se controla con los comandos
#DEFINE LED_RX      PORTB,1             ; LED que cambia con cada caracter recibido

VALOR_SPBRG     EQU     D'25'           ; 9600 bit/s con BRGH = 1 y Fosc = 4 MHz
CR              EQU     0x0D            ; retorno de carro (tecla ENTER)
LF              EQU     0x0A            ; salto de linea

;------------------------------------------------------------------------------
;  VARIABLES EN RAM (banco 0, desde la direccion 0x20)
;------------------------------------------------------------------------------
        CBLOCK  0x20
        DATO_RX                         ; ultimo caracter recibido
        CONT_RX                         ; numero de caracteres recibidos (0 a 255)
        ESTADO                          ; bit 0 = 1 si el LED SALIDA esta encendido
        CENT                            ; centenas  (conversion a decimal)
        DECE                            ; decenas
        UNID                            ; unidades
        TEMP                            ; auxiliar de la conversion
        PUNTERO                         ; posicion del caracter en la tabla de textos
        ENDC

;==============================================================================
;  VECTORES
;==============================================================================
        ORG     0x000
        GOTO    INICIO

        ORG     0x004                   ; vector de interrupcion (no se usan)
        RETFIE

;==============================================================================
;  PROGRAMA PRINCIPAL
;==============================================================================
INICIO:
        ;--- Puertos y USART: registros del banco 1 -----------------------
        BANKSEL TRISB                   ; activa el banco 1
        MOVLW   0x06
        MOVWF   ADCON1                  ; PORTA y PORTE digitales (no se usa el ADC)
        MOVLW   b'11111100'             ; RB0 y RB1 salidas (LEDs), el resto entradas
        MOVWF   TRISB
        MOVLW   b'11000000'             ; RC7 = 1 y RC6 = 1 (los exige la USART);
        MOVWF   TRISC                   ; RC5..RC0 salidas (sin uso)
        MOVLW   VALOR_SPBRG             ; velocidad: 9600 bit/s
        MOVWF   SPBRG
        MOVLW   b'00100100'             ; TXEN = 1 (transmisor encendido), SYNC = 0
        MOVWF   TXSTA                   ; (asincrono), BRGH = 1 (alta velocidad)

        ;--- Receptor y valores iniciales: banco 0 ------------------------
        BANKSEL RCSTA                   ; activa el banco 0
        MOVLW   b'10010000'             ; SPEN = 1 (puerto serie encendido),
        MOVWF   RCSTA                   ; CREN = 1 (recepcion continua)
        CLRF    PORTB                   ; LEDs apagados
        CLRF    CONT_RX                 ; ningun caracter recibido todavia
        CLRF    ESTADO                  ; LED SALIDA apagado

        ;--- Mensajes de bienvenida ---------------------------------------
        MOVLW   MSG_TITULO - TABLA      ; W = posicion del texto en la TABLA
        CALL    TX_Cadena
        MOVLW   MSG_MENU - TABLA
        CALL    TX_Cadena
        MOVLW   MSG_INDICADOR - TABLA   ; "> "
        CALL    TX_Cadena

;------------------------------------------------------------------------------
;  LAZO PRINCIPAL: espera un caracter, lo procesa y vuelve a esperar
;------------------------------------------------------------------------------
PRINCIPAL:
        CALL    RX_Leer                 ; espera hasta que llegue un caracter valido
                                        ; (queda en DATO_RX y en W)

        ;--- CR y LF se ignoran (los envia la tecla ENTER) ---
        ;    XORLW k deja Z = 1 si W era igual a k (todos los bits iguales -> 0)
        MOVF    DATO_RX,W
        XORLW   CR
        BTFSC   STATUS,Z                ; era CR? entonces vuelve a esperar
        GOTO    PRINCIPAL
        MOVF    DATO_RX,W
        XORLW   LF
        BTFSC   STATUS,Z                ; era LF? entonces vuelve a esperar
        GOTO    PRINCIPAL

        ;--- caracter normal: contarlo, parpadear el LED RX y hacer eco ---
        INCF    CONT_RX,F               ; un caracter mas (255 + 1 = 0)
        MOVLW   b'00000010'             ; XOR con un 1 en el bit 1 invierte RB1
        XORWF   PORTB,F                 ; el LED RX cambia de estado
        MOVF    DATO_RX,W
        CALL    TX_Byte                 ; eco: devuelve el mismo caracter
        MOVLW   MSG_CRLF - TABLA
        CALL    TX_Cadena               ; nueva linea en el terminal

        ;--- identificar el comando ---
        MOVF    DATO_RX,W
        XORLW   '1'
        BTFSC   STATUS,Z                ; es '1'?
        GOTO    CMD_ENCENDER
        MOVF    DATO_RX,W
        XORLW   '0'
        BTFSC   STATUS,Z                ; es '0'?
        GOTO    CMD_APAGAR
        MOVF    DATO_RX,W
        ANDLW   b'11011111'             ; pone el bit 5 en 0: convierte minuscula en
                                        ; mayuscula ('e' = 0x65 -> 'E' = 0x45)
        XORLW   'E'
        BTFSC   STATUS,Z                ; es 'E' o 'e'?
        GOTO    CMD_ESTADO

        MOVLW   MSG_INVALIDO - TABLA    ; ninguno de los anteriores
        CALL    TX_Cadena
        GOTO    FIN_COMANDO

CMD_ENCENDER:
        BSF     LED_SALIDA              ; RB0 = 1: LED encendido
        BSF     ESTADO,0                ; se recuerda el estado en RAM
        MOVLW   MSG_LED_ON - TABLA
        CALL    TX_Cadena               ; "LED ENCENDIDO"
        GOTO    FIN_COMANDO

CMD_APAGAR:
        BCF     LED_SALIDA              ; RB0 = 0: LED apagado
        BCF     ESTADO,0
        MOVLW   MSG_LED_OFF - TABLA
        CALL    TX_Cadena               ; "LED APAGADO"
        GOTO    FIN_COMANDO

CMD_ESTADO:                             ; responde, por ejemplo:  LED=SI  CARACTERES=007
        MOVLW   MSG_EST_LED - TABLA
        CALL    TX_Cadena               ; "LED="
        MOVLW   MSG_SI - TABLA          ; supone que esta encendido...
        BTFSS   ESTADO,0                ; ESTADO,0 = 1? entonces salta y deja "SI"
        MOVLW   MSG_NO - TABLA          ; ...si no, cambia a "NO"
        CALL    TX_Cadena
        MOVLW   MSG_EST_CONT - TABLA
        CALL    TX_Cadena               ; "  CARACTERES="
        MOVF    CONT_RX,W
        CALL    BinADec                 ; CENT, DECE, UNID
        MOVF    CENT,W                  ; los tres digitos se envian siempre:
        ADDLW   '0'                     ; asi quedan los ceros a la izquierda (007)
        CALL    TX_Byte                 ; digito + 0x30 = su caracter ASCII
        MOVF    DECE,W
        ADDLW   '0'
        CALL    TX_Byte
        MOVF    UNID,W
        ADDLW   '0'
        CALL    TX_Byte
        MOVLW   MSG_CRLF - TABLA
        CALL    TX_Cadena

FIN_COMANDO:
        MOVLW   MSG_INDICADOR - TABLA   ; "> " para el siguiente comando
        CALL    TX_Cadena
        GOTO    PRINCIPAL

;==============================================================================
;  RX_Leer: espera un caracter recibido sin errores y lo devuelve en W y en
;  DATO_RX. Esta es la recepcion "por sondeo": el programa pregunta una y
;  otra vez por la bandera RCIF en lugar de usar una interrupcion.
;==============================================================================
RX_Leer:
        BTFSC   RCSTA,OERR              ; hubo desbordamiento? (OERR = 1)
        GOTO    RX_DESBORDE
        BTFSS   PIR1,RCIF               ; RCIF = 1 (llego un caracter)? salta el GOTO
        GOTO    RX_Leer                 ; todavia no: sigue esperando
        BTFSC   RCSTA,FERR              ; el caracter llego con error de trama?
        GOTO    RX_ERROR_TRAMA          ; (FERR se revisa ANTES de leer RCREG)
        MOVF    RCREG,W                 ; lee el caracter (RCIF baja sola)
        MOVWF   DATO_RX
        RETURN

RX_DESBORDE:                            ; OERR: reinicia el receptor
        BCF     RCSTA,CREN              ; CREN = 0 borra OERR...
        BSF     RCSTA,CREN              ; ...y CREN = 1 vuelve a recibir
        GOTO    RX_Leer

RX_ERROR_TRAMA:                         ; FERR: se lee y se descarta el caracter danado
        MOVF    RCREG,W
        GOTO    RX_Leer

;==============================================================================
;  TX_Byte: envia el caracter que esta en W.
;  Espera a que TXREG este libre (TXIF = 1) y escribe el caracter. La USART
;  lo transmite sola, bit a bit, mientras el programa sigue.
;==============================================================================
TX_Byte:
        BTFSS   PIR1,TXIF               ; TXIF = 1 (TXREG libre)? salta el GOTO
        GOTO    TX_Byte                 ; ocupado: espera (W no se modifica)
        MOVWF   TXREG                   ; inicia la transmision del caracter
        RETURN

;==============================================================================
;  TX_Cadena: envia un texto de la TABLA, desde la posicion que llega en W
;  hasta el 0 que marca su final.
;==============================================================================
TX_Cadena:
        MOVWF   PUNTERO
TXC_SIGUIENTE:
        CALL    LeerTabla               ; W = caracter de la tabla
        ANDLW   0xFF                    ; Z = 1 si W = 0 (fin del texto)
        BTFSC   STATUS,Z
        RETURN
        CALL    TX_Byte
        INCF    PUNTERO,F
        GOTO    TXC_SIGUIENTE

;==============================================================================
;  BinADec: numero de 8 bits en W -> CENT, DECE, UNID (restas sucesivas).
;  SUBWF f,W calcula W = f - W y deja C = 1 si f >= W (SI se podia restar)
;  o C = 0 si f < W (NO se podia restar).
;  Ejemplo: 207 -> se resta 100 dos veces (queda 7) -> ninguna vez 10 ->
;  CENT = 2, DECE = 0, UNID = 7.
;==============================================================================
BinADec:
        MOVWF   TEMP
        CLRF    CENT
        CLRF    DECE
BD_CENTENAS:
        MOVLW   D'100'
        SUBWF   TEMP,W                  ; W = TEMP - 100
        BTFSS   STATUS,C                ; TEMP >= 100? salta el GOTO
        GOTO    BD_DECENAS
        MOVWF   TEMP
        INCF    CENT,F
        GOTO    BD_CENTENAS
BD_DECENAS:
        MOVLW   D'10'
        SUBWF   TEMP,W                  ; W = TEMP - 10
        BTFSS   STATUS,C                ; TEMP >= 10? salta el GOTO
        GOTO    BD_UNIDADES
        MOVWF   TEMP
        INCF    DECE,F
        GOTO    BD_DECENAS
BD_UNIDADES:
        MOVF    TEMP,W
        MOVWF   UNID
        RETURN

;==============================================================================
;  LeerTabla: devuelve en W el caracter numero PUNTERO de la TABLA.
;  * DT "ABC",0 genera las instrucciones RETLW 'A', RETLW 'B', RETLW 'C',
;    RETLW 0. RETLW k regresa de la subrutina con k en W.
;  * Escribir en PCL produce un salto a la direccion PCLATH:PCL (13 bits).
;    Se calcula TABLA + PUNTERO completo: byte bajo en PCL, byte alto en
;    PCLATH; si al sumar el byte bajo hay acarreo (C = 1), la tabla cruzo
;    un limite de 256 instrucciones y se suma 1 a PCLATH.
;  * El programa cabe en la pagina 0 (menos de 2048 instrucciones), por eso
;    los bits 4 y 3 de PCLATH quedan en 0 y no afectan los GOTO y CALL.
;  * PUNTERO es de 8 bits: todos los textos juntos deben ocupar menos de
;    256 posiciones (aqui ocupan menos de 200).
;==============================================================================
LeerTabla:
        MOVLW   HIGH TABLA
        MOVWF   PCLATH
        MOVF    PUNTERO,W
        ADDLW   LOW TABLA
        BTFSC   STATUS,C
        INCF    PCLATH,F
        MOVWF   PCL                     ; salta al RETLW que corresponde

TABLA:
MSG_TITULO      DT      CR,LF,"=== EJEMPLO USART 9600 8N1 ===",CR,LF,0
MSG_MENU        DT      "1=ENCENDER LED  0=APAGAR LED  E=ESTADO",CR,LF,0
MSG_INDICADOR   DT      "> ",0
MSG_CRLF        DT      CR,LF,0
MSG_LED_ON      DT      "LED ENCENDIDO",CR,LF,0
MSG_LED_OFF     DT      "LED APAGADO",CR,LF,0
MSG_INVALIDO    DT      "COMANDO NO VALIDO",CR,LF,0
MSG_EST_LED     DT      "LED=",0
MSG_SI          DT      "SI",0
MSG_NO          DT      "NO",0
MSG_EST_CONT    DT      "  CARACTERES=",0
FIN_TABLA

        IF (FIN_TABLA - TABLA) > D'256'
        ERROR "Los textos ocupan mas de 256 posiciones: PUNTERO de 8 bits no alcanza"
        ENDIF

        END
