;==============================================================================
;  EJEMPLO A - LCD 16x2 EN MODO DE 4 BITS: CONTADOR DE PULSACIONES
;  Electronica Digital II - Programa de Ingenieria Electronica - UPTC Tunja
;------------------------------------------------------------------------------
;  Microcontrolador : PIC16F877A
;  Reloj            : cristal externo de 4 MHz (oscilador en modo XT)
;  Ensamblador      : MPASM v5.87 (incluido en MPLAB X IDE v5.35)
;  Simulacion       : Proteus 8 Professional
;==============================================================================
;
;  QUE HACE ESTE PROGRAMA
;  ----------------------
;  1. Inicializa un LCD de 16 caracteres x 2 lineas (controlador HD44780,
;     en Proteus se llama LM016L) en el modo de 4 bits.
;  2. En la linea 1 escribe un titulo fijo:      CONTADOR EVENTOS
;  3. En la linea 2 escribe:                     PULSOS:   0
;     y despues del texto muestra un contador de 0 a 255 en decimal,
;     alineado a la derecha; los ceros a la izquierda se cambian por
;     espacios (se ve "  7", " 42", "255", nunca "007").
;  4. Cada pulsacion del boton SUMAR (RB0) suma 1 al contador. Despues de
;     255 el contador vuelve a 0, porque es una variable de 8 bits.
;  5. Una pulsacion del boton BORRAR (RB1) pone el contador en 0.
;
;  CONEXIONES (las mismas del esquematico de este ejemplo)
;  -------------------------------------------------------
;   Pin del PIC         Va a                         Comentario
;   RB0  (pin 33)  <--  pulsador SUMAR a GND         + resistencia de 10 k a +5 V
;   RB1  (pin 34)  <--  pulsador BORRAR a GND        + resistencia de 10 k a +5 V
;   RD2  (pin 21)  -->  RS del LCD (pin 4)           0 = comando, 1 = dato
;   RD3  (pin 22)  -->  E  del LCD (pin 6)           pulso de habilitacion
;   RD4  (pin 27)  -->  D4 del LCD (pin 11)
;   RD5  (pin 28)  -->  D5 del LCD (pin 12)
;   RD6  (pin 29)  -->  D6 del LCD (pin 13)
;   RD7  (pin 30)  -->  D7 del LCD (pin 14)
;   RW  del LCD (pin 5) a GND: el PIC solo escribe en el LCD, nunca lee.
;   D0 a D3 del LCD (pines 7 a 10) sin conectar: en 4 bits no se usan.
;   VSS (pin 1) a GND, VDD (pin 2) a +5 V, VEE (pin 3) al cursor de un
;   potenciometro de 10 k entre +5 V y GND (ajusta el contraste).
;   OSC1 (pin 13) y OSC2 (pin 14): cristal de 4 MHz, cada pin con 22 pF a GND.
;   MCLR (pin 1): resistencia de 10 k a +5 V y pulsador de reinicio a GND.
;
;  POR QUE LOS PULSADORES LEEN 0 CUANDO SE OPRIMEN
;  -----------------------------------------------
;  La resistencia de 10 k ("pull-up") mantiene el pin en +5 V (1 logico)
;  mientras el pulsador esta abierto. Al oprimirlo, el pulsador une el pin
;  con GND y el pin lee 0. Por eso el programa pregunta "el pin es 0?" para
;  saber si el boton esta oprimido.
;
;  EL TIEMPO EN EL PIC CON UN CRISTAL DE 4 MHz
;  -------------------------------------------
;  El PIC necesita 4 periodos del reloj para ejecutar una instruccion:
;      ciclo de instruccion = 4 / 4 MHz = 1 microsegundo (1 us).
;  - La mayoria de instrucciones tardan 1 ciclo = 1 us.
;  - GOTO, CALL, RETURN, RETLW y RETFIE tardan 2 ciclos = 2 us.
;  - DECFSZ, INCFSZ, BTFSS y BTFSC tardan 1 ciclo si NO saltan y 2 ciclos
;    si saltan la siguiente instruccion.
;  Con estas reglas se calculan exactamente los retardos del final.
;
;  COMO FUNCIONA EL LCD HD44780 (todo lo necesario para este programa)
;  -------------------------------------------------------------------
;  * El LCD recibe dos clases de bytes:
;      RS = 0  -> el byte es un COMANDO (borrar, mover el cursor, etc.)
;      RS = 1  -> el byte es un DATO: el codigo ASCII del caracter que se
;                 escribe en la posicion del cursor ('A' = 0x41, '0' = 0x30).
;  * El LCD toma lo que hay en sus lineas de datos en el FLANCO DE BAJADA
;    de E (cuando E pasa de 1 a 0). E debe estar en 1 al menos 0,23 us;
;    aqui dura 2 us.
;  * MODO DE 4 BITS: solo se usan D4 a D7. Cada byte se envia en dos
;    mitades de 4 bits ("nibbles"): primero el nibble ALTO (bits 7 a 4) y
;    despues el nibble BAJO (bits 3 a 0), cada uno con su pulso en E.
;    Como D4..D7 estan en RD4..RD7, el nibble se escribe directamente en
;    los 4 bits altos de PORTD.
;  * Despues de cada comando o dato el LCD necesita tiempo para trabajar:
;      - la mayoria de comandos y todos los datos: 37 us  (aqui se esperan 50 us)
;      - borrar pantalla (0x01) y cursor al inicio (0x02): 1,52 ms
;        (aqui se esperan 2 ms)
;  * Comandos usados en este programa:
;      0x28  Function set: interfaz de 4 bits, 2 lineas, caracteres de 5x8
;            (bits 0 0 1 DL N F x x con DL=0 -> 4 bits, N=1 -> 2 lineas,
;             F=0 -> 5x8 puntos).
;      0x08  Display off: apaga la pantalla mientras se configura.
;      0x01  Clear display: borra todo y pone el cursor en la linea 1, columna 0.
;      0x06  Entry mode set: despues de cada caracter el cursor avanza a la
;            derecha y la pantalla no se desplaza.
;      0x0C  Display on: pantalla encendida, cursor oculto, sin parpadeo
;            (bits 0 0 0 0 1 D C B con D=1 pantalla, C=0 sin cursor,
;             B=0 sin parpadeo).
;      0x80 + col   Lleva el cursor a la linea 1, columna col (0 a 15).
;      0xC0 + col   Lleva el cursor a la linea 2, columna col (0 a 15).
;            (La memoria de la linea 1 empieza en la direccion 0x00 y la de
;             la linea 2 en 0x40; el comando "fijar direccion" es 0x80 + direccion.)
;  * SECUENCIA DE ARRANQUE EN 4 BITS: al encender, el LCD esta en modo de
;    8 bits y no se sabe en que estado quedo. La secuencia segura es:
;      esperar mas de 40 ms, enviar el nibble 0x3 y esperar 5 ms, enviar 0x3
;      y esperar mas de 100 us, enviar 0x3, y luego enviar 0x2, que lo pasa
;      a 4 bits. Desde ahi cada byte se envia en dos nibbles.
;
;  BANCOS DE MEMORIA DE DATOS
;  --------------------------
;  Los registros del PIC16F877A estan repartidos en 4 bancos. Los bits
;  RP1 y RP0 del registro STATUS eligen el banco activo. Por ejemplo,
;  PORTB y PORTD estan en el banco 0 y TRISB, TRISD y ADCON1 en el banco 1.
;  La directiva BANKSEL <registro> escribe RP1 y RP0 por nosotros para que
;  quede activo el banco de ese registro. STATUS, PCL, PCLATH e INTCON se
;  ven en los cuatro bancos.
;
;  REGISTROS TRIS (direccion de los pines)
;  ---------------------------------------
;  Cada bit de TRISx dice si el pin correspondiente de PORTx es:
;      1 = entrada (Input)     0 = salida (Output)
;  Al encender, todos los TRIS valen 1 (todo entrada).
;
;==============================================================================

        LIST    P=16F877A               ; le dice al ensamblador el micro usado
        #INCLUDE <P16F877A.INC>         ; nombres de registros y bits (PORTB, STATUS, Z, C...)
        ERRORLEVEL -302                 ; oculta el aviso "el registro no esta en el banco 0"
                                        ; (solo es un recordatorio: los bancos se
                                        ;  manejan con BANKSEL)

;------------------------------------------------------------------------------
;  PALABRA DE CONFIGURACION (se graba junto con el programa)
;   _XT_OSC    oscilador XT: el adecuado para cristales de 1 a 4 MHz
;   _WDT_OFF   perro guardian apagado (si estuviera encendido reiniciaria
;              el PIC cada ~18 ms porque el programa no lo atiende)
;   _PWRTE_ON  al encender, el PIC espera 72 ms antes de arrancar (la
;              fuente y el cristal se estabilizan)
;   _BOREN_ON  reinicia el PIC si VDD baja de unos 4 V
;   _LVP_OFF   programacion en bajo voltaje apagada: RB3 queda como pin normal
;   _CPD_OFF, _WRT_OFF, _CP_OFF  sin proteccion de memoria
;   El depurador en circuito no se nombra: queda apagado (RB6 y RB7 libres)
;------------------------------------------------------------------------------
    __CONFIG _XT_OSC & _WDT_OFF & _PWRTE_ON & _BOREN_ON & _LVP_OFF & _CPD_OFF & _WRT_OFF & _CP_OFF

;------------------------------------------------------------------------------
;  NOMBRES DE LOS PINES (#DEFINE reemplaza el nombre por "registro,bit")
;------------------------------------------------------------------------------
#DEFINE LCD_RS      PORTD,2             ; RS del LCD
#DEFINE LCD_E       PORTD,3             ; E del LCD
#DEFINE BTN_SUMAR   PORTB,0             ; pulsador SUMAR  (0 = oprimido)
#DEFINE BTN_BORRAR  PORTB,1             ; pulsador BORRAR (0 = oprimido)

;------------------------------------------------------------------------------
;  CONSTANTES
;------------------------------------------------------------------------------
T_ANTIRREBOTE   EQU     D'20'           ; ms que se espera para que el contacto
                                        ; del pulsador deje de rebotar

;------------------------------------------------------------------------------
;  VARIABLES EN RAM
;  CBLOCK asigna una direccion a cada nombre, empezando en 0x20, que es la
;  primera posicion libre de RAM del banco 0 (de 0x20 a 0x7F hay 96 bytes).
;------------------------------------------------------------------------------
        CBLOCK  0x20
        CONTADOR                        ; el numero de pulsaciones (0 a 255)
        CENT                            ; centenas  del numero convertido (0 a 2)
        DECE                            ; decenas   del numero convertido (0 a 9)
        UNID                            ; unidades  del numero convertido (0 a 9)
        TEMP                            ; auxiliar de la conversion a decimal
        LCD_BYTE                        ; copia del byte que se envia al LCD
        LCD_TMP                         ; auxiliar para armar el nibble
        PUNTERO                         ; posicion del caracter dentro de la tabla de textos
        CONT_MS                         ; contador de milisegundos de los retardos
        CONT_US                         ; contador interno de los retardos
        ENDC

;==============================================================================
;  VECTORES
;  Al encender o reiniciar, el PIC empieza a ejecutar en la direccion 0x000.
;  La direccion 0x004 es el vector de interrupcion; este programa no usa
;  interrupciones, pero se deja un RETFIE por seguridad.
;==============================================================================
        ORG     0x000
        GOTO    INICIO                  ; salta por encima del vector 0x004

        ORG     0x004
        RETFIE                          ; (no se usan interrupciones)

;==============================================================================
;  PROGRAMA PRINCIPAL
;==============================================================================
INICIO:
        ;--- Configuracion de puertos (registros del banco 1) ---------------
        BANKSEL ADCON1                  ; activa el banco 1
        MOVLW   0x06                    ; ADCON1 = 0x06: PORTA y PORTE digitales.
        MOVWF   ADCON1                  ; (al encender son entradas analogicas; aqui
                                        ;  no se usan, pero es buena costumbre)
        MOVLW   b'11111111'             ; TRISB: todo PORTB como entrada
        MOVWF   TRISB                   ; (RB0 y RB1 leen los pulsadores)
        CLRF    TRISD                   ; TRISD = 0: todo PORTD como salida
                                        ; (RS, E y D4..D7 del LCD; RD0 y RD1 sin uso)
        BANKSEL PORTD                   ; vuelve al banco 0
        CLRF    PORTD                   ; RS = 0, E = 0 y datos en 0

        CLRF    CONTADOR                ; el conteo empieza en 0

        ;--- Arranque del LCD y textos fijos -----------------------------
        CALL    LCD_Iniciar             ; modo 4 bits, 2 lineas, pantalla limpia

        MOVLW   0x80                    ; cursor en linea 1, columna 0
        CALL    LCD_Comando
        MOVLW   MSG_TITULO - TABLA      ; W = posicion del texto dentro de TABLA
        CALL    LCD_Cadena              ; escribe "CONTADOR EVENTOS" (16 caracteres)

        MOVLW   0xC0                    ; cursor en linea 2, columna 0
        CALL    LCD_Comando
        MOVLW   MSG_PULSOS - TABLA
        CALL    LCD_Cadena              ; escribe "PULSOS: " (columnas 0 a 7)

        CALL    Mostrar                 ; escribe el valor inicial (0)

;------------------------------------------------------------------------------
;  LAZO PRINCIPAL: revisa los dos pulsadores una y otra vez
;------------------------------------------------------------------------------
PRINCIPAL:
        BTFSS   BTN_SUMAR               ; RB0 = 1 (suelto)? entonces salta el GOTO
        GOTO    SUMAR                   ; RB0 = 0: SUMAR esta oprimido
        BTFSS   BTN_BORRAR              ; RB1 = 1 (suelto)? entonces salta el GOTO
        GOTO    BORRAR                  ; RB1 = 0: BORRAR esta oprimido
        GOTO    PRINCIPAL               ; ninguno oprimido: vuelve a revisar

;------------------------------------------------------------------------------
;  SUMAR: antirrebote, suma 1, actualiza el LCD y espera a que suelten
;  Un contacto mecanico "rebota": al cerrarse abre y cierra varias veces
;  durante unos milisegundos. Sin antirrebote, una pulsacion contaria
;  varias veces. Solucion: al ver el 0, esperar 20 ms y volver a mirar.
;------------------------------------------------------------------------------
SUMAR:
        MOVLW   T_ANTIRREBOTE
        CALL    Retardo_ms              ; espera 20 ms
        BTFSC   BTN_SUMAR               ; sigue en 0 (oprimido)? entonces salta el GOTO
        GOTO    PRINCIPAL               ; volvio a 1: era ruido o rebote, se ignora
        INCF    CONTADOR,F              ; CONTADOR = CONTADOR + 1 (255 + 1 = 0)
        CALL    Mostrar                 ; escribe el nuevo valor en el LCD
ESPERA_SUMAR:
        BTFSS   BTN_SUMAR               ; ya lo soltaron (RB0 = 1)? sale del lazo
        GOTO    ESPERA_SUMAR            ; sigue oprimido: espera (una pulsacion = 1 cuenta)
        MOVLW   T_ANTIRREBOTE
        CALL    Retardo_ms              ; antirrebote tambien al soltar
        GOTO    PRINCIPAL

;------------------------------------------------------------------------------
;  BORRAR: igual que SUMAR, pero pone el contador en 0
;------------------------------------------------------------------------------
BORRAR:
        MOVLW   T_ANTIRREBOTE
        CALL    Retardo_ms
        BTFSC   BTN_BORRAR
        GOTO    PRINCIPAL
        CLRF    CONTADOR                ; CONTADOR = 0
        CALL    Mostrar
ESPERA_BORRAR:
        BTFSS   BTN_BORRAR
        GOTO    ESPERA_BORRAR
        MOVLW   T_ANTIRREBOTE
        CALL    Retardo_ms
        GOTO    PRINCIPAL

;==============================================================================
;  Mostrar: escribe CONTADOR en la linea 2, columnas 8, 9 y 10, alineado a
;  la derecha y cambiando los ceros de la izquierda por espacios.
;    CONTADOR =   7  ->  "  7"
;    CONTADOR =  42  ->  " 42"
;    CONTADOR = 105  ->  "105"   (el 0 del medio SI se escribe)
;  Para convertir un digito (0 a 9) en su caracter ASCII se le suma 0x30,
;  el codigo de '0': 0 -> '0' (0x30), 7 -> '7' (0x37).
;==============================================================================
Mostrar:
        MOVLW   0xC8                    ; cursor en linea 2, columna 8 (0xC0 + 8)
        CALL    LCD_Comando
        MOVF    CONTADOR,W              ; W = numero a mostrar
        CALL    BinADec                 ; CENT, DECE y UNID quedan con los digitos

        ;--- centenas: si son 0, se escribe un espacio ---
        MOVF    CENT,W                  ; MOVF pone Z = 1 si el valor es 0
        BTFSC   STATUS,Z                ; Z = 0 (hay centenas)? salta el GOTO
        GOTO    CENT_ES_CERO
        ADDLW   '0'                     ; digito -> ASCII
        CALL    LCD_Dato                ; escribe la centena
        GOTO    ESCRIBIR_DECENA         ; con centena, la decena se escribe siempre

CENT_ES_CERO:
        MOVLW   ' '                     ; espacio en lugar del 0
        CALL    LCD_Dato
        ;--- decenas: si centenas y decenas son 0, tambien espacio ---
        MOVF    DECE,W
        BTFSC   STATUS,Z                ; Z = 0 (hay decenas)? salta el GOTO
        GOTO    DECE_ES_CERO

ESCRIBIR_DECENA:
        MOVF    DECE,W
        ADDLW   '0'
        CALL    LCD_Dato                ; escribe la decena
        GOTO    ESCRIBIR_UNIDAD

DECE_ES_CERO:
        MOVLW   ' '
        CALL    LCD_Dato

ESCRIBIR_UNIDAD:                        ; la unidad se escribe siempre (para que 0 se vea "  0")
        MOVF    UNID,W
        ADDLW   '0'
        CALL    LCD_Dato
        RETURN

;==============================================================================
;  BinADec: convierte un numero binario de 8 bits (0 a 255) a tres digitos
;  decimales por restas sucesivas.
;    Entrada: W = numero.     Salida: CENT, DECE, UNID (cada uno de 0 a 9).
;  Idea: se resta 100 mientras se pueda (cada resta suma 1 a las centenas);
;  luego se resta 10 mientras se pueda (decenas); lo que queda son las
;  unidades. Ejemplo: 237 -> 2 restas de 100 (queda 37) -> 3 restas de 10
;  (queda 7) -> CENT = 2, DECE = 3, UNID = 7.
;
;  Como se sabe si "se puede restar": SUBWF f,W calcula W = f - W y deja
;  el bit C (carry) de STATUS en:
;      C = 1 si f >= W  (el resultado no es negativo: SI se podia restar)
;      C = 0 si f <  W  (el resultado seria negativo: NO se podia restar)
;  OJO: en la resta el carry funciona "al reves" de lo que se esperaria
;  de un "prestamo": C = 1 significa que NO hubo prestamo.
;==============================================================================
BinADec:
        MOVWF   TEMP                    ; TEMP = numero a convertir
        CLRF    CENT
        CLRF    DECE
BD_CENTENAS:
        MOVLW   D'100'
        SUBWF   TEMP,W                  ; W = TEMP - 100
        BTFSS   STATUS,C                ; C = 1 (TEMP >= 100)? salta el GOTO
        GOTO    BD_DECENAS              ; TEMP < 100: ya no hay mas centenas
        MOVWF   TEMP                    ; guarda TEMP - 100
        INCF    CENT,F                  ; una centena mas
        GOTO    BD_CENTENAS
BD_DECENAS:
        MOVLW   D'10'
        SUBWF   TEMP,W                  ; W = TEMP - 10
        BTFSS   STATUS,C                ; C = 1 (TEMP >= 10)? salta el GOTO
        GOTO    BD_UNIDADES
        MOVWF   TEMP
        INCF    DECE,F                  ; una decena mas
        GOTO    BD_DECENAS
BD_UNIDADES:
        MOVF    TEMP,W                  ; lo que queda (0 a 9) son las unidades
        MOVWF   UNID
        RETURN

;==============================================================================
;  RUTINAS DEL LCD EN MODO DE 4 BITS
;==============================================================================

;------------------------------------------------------------------------------
;  LCD_Iniciar: secuencia de arranque (ver la explicacion del encabezado)
;------------------------------------------------------------------------------
LCD_Iniciar:
        MOVLW   D'50'
        CALL    Retardo_ms              ; 50 ms: el LCD necesita mas de 40 ms tras encender
        BCF     LCD_RS                  ; RS = 0: todo lo que sigue son comandos

        MOVLW   0x30                    ; nibble 0x3 (va en los bits 7..4 de W)
        CALL    LCD_Nibble
        MOVLW   D'5'
        CALL    Retardo_ms              ; mas de 4,1 ms

        MOVLW   0x30                    ; nibble 0x3 otra vez
        CALL    LCD_Nibble
        MOVLW   D'1'
        CALL    Retardo_ms              ; mas de 100 us

        MOVLW   0x30                    ; nibble 0x3 por tercera vez
        CALL    LCD_Nibble
        MOVLW   D'1'
        CALL    Retardo_ms

        MOVLW   0x20                    ; nibble 0x2: pasa a la interfaz de 4 bits
        CALL    LCD_Nibble
        MOVLW   D'1'
        CALL    Retardo_ms

        ;--- desde aqui cada comando se envia completo, en dos nibbles ---
        MOVLW   0x28                    ; 4 bits, 2 lineas, 5x8
        CALL    LCD_Comando
        MOVLW   0x08                    ; pantalla apagada
        CALL    LCD_Comando
        MOVLW   0x01                    ; borrar pantalla
        CALL    LCD_Comando
        MOVLW   D'2'
        CALL    Retardo_ms              ; borrar tarda 1,52 ms: se esperan 2 ms
        MOVLW   0x06                    ; el cursor avanza a la derecha
        CALL    LCD_Comando
        MOVLW   0x0C                    ; pantalla encendida, sin cursor
        CALL    LCD_Comando
        RETURN

;------------------------------------------------------------------------------
;  LCD_Comando: envia el byte de W como COMANDO (RS = 0)
;  LCD_Dato   : envia el byte de W como DATO, es decir, un caracter (RS = 1)
;  Las dos comparten el final (LCD_Byte), que envia los dos nibbles y espera
;  50 us a que el LCD termine.
;------------------------------------------------------------------------------
LCD_Comando:
        BCF     LCD_RS                  ; RS = 0 -> comando
        GOTO    LCD_Byte
LCD_Dato:
        BSF     LCD_RS                  ; RS = 1 -> dato (caracter)
LCD_Byte:
        MOVWF   LCD_BYTE                ; guarda el byte completo
        CALL    LCD_Nibble              ; envia el nibble ALTO (bits 7..4 de W)
        SWAPF   LCD_BYTE,W              ; SWAPF intercambia las mitades: W = bits 3..0 en 7..4
        CALL    LCD_Nibble              ; envia el nibble BAJO
        CALL    Retardo_50us            ; tiempo de ejecucion del LCD (37 us)
        RETURN

;------------------------------------------------------------------------------
;  LCD_Nibble: pone los bits 7..4 de W en RD7..RD4 (D7..D4 del LCD) sin
;  cambiar RD3..RD0 (E, RS y los dos pines libres), y da un pulso en E.
;    1. LCD_TMP = W con los 4 bits bajos en 0           (nibble nuevo)
;    2. W = PORTD con los 4 bits altos en 0             (RD3..RD0 actuales)
;    3. W = W OR LCD_TMP y se escribe en PORTD          (une las dos partes)
;    4. E = 1, espera, E = 0: el LCD lee D7..D4 en el flanco de bajada.
;------------------------------------------------------------------------------
LCD_Nibble:
        ANDLW   0xF0                    ; deja solo los bits 7..4
        MOVWF   LCD_TMP
        MOVF    PORTD,W                 ; lee el estado actual de PORTD
        ANDLW   0x0F                    ; conserva RD3..RD0 (E, RS, RD1, RD0)
        IORWF   LCD_TMP,W               ; agrega el nibble en RD7..RD4
        MOVWF   PORTD                   ; los datos quedan en D7..D4 del LCD
        BSF     LCD_E                   ; E = 1
        NOP                             ; E dura 2 us en 1 (el minimo es 0,23 us)
        BCF     LCD_E                   ; E = 0: flanco de bajada, el LCD toma el nibble
        RETURN

;------------------------------------------------------------------------------
;  LCD_Cadena: escribe en el LCD un texto de la TABLA, desde la posicion que
;  llega en W hasta encontrar un 0 (el 0 marca el final de cada texto).
;------------------------------------------------------------------------------
LCD_Cadena:
        MOVWF   PUNTERO                 ; PUNTERO = posicion del primer caracter
LC_SIGUIENTE:
        CALL    LeerTabla               ; W = caracter numero PUNTERO de la tabla
        ANDLW   0xFF                    ; no cambia W, pero pone Z = 1 si W = 0
        BTFSC   STATUS,Z                ; es el 0 final? entonces RETURN
        RETURN
        CALL    LCD_Dato                ; escribe el caracter
        INCF    PUNTERO,F               ; pasa al siguiente
        GOTO    LC_SIGUIENTE

;------------------------------------------------------------------------------
;  LeerTabla: devuelve en W el caracter numero PUNTERO de la TABLA.
;
;  Como funciona una tabla en el PIC16:
;  * La directiva DT "ABC" genera una instruccion RETLW por caracter:
;        RETLW 'A'    RETLW 'B'    RETLW 'C'
;    RETLW k regresa de la subrutina con la constante k en W.
;  * El contador de programa (PC) tiene 13 bits. Su byte bajo es el
;    registro PCL y sus 5 bits altos se toman de PCLATH cuando se escribe
;    en PCL. Escribir en PCL es un salto: el PIC continua en la direccion
;    PCLATH:PCL.
;  * Por eso se calcula la direccion completa TABLA + PUNTERO: el byte bajo
;    va a PCL y el byte alto a PCLATH. Si al sumar el byte bajo hay acarreo
;    (C = 1), la tabla cruzo un limite de 256 instrucciones y se suma 1 a
;    PCLATH. Sin esta correccion el salto caeria en un lugar equivocado.
;  * El salto cae en un RETLW, que regresa a quien llamo a LeerTabla con el
;    caracter en W.
;  * HIGH TABLA y LOW TABLA son el byte alto y el byte bajo de la direccion
;    de la etiqueta TABLA; los calcula el ensamblador.
;  * Este programa ocupa menos de 2048 instrucciones (pagina 0), asi que los
;    bits 4 y 3 de PCLATH siempre quedan en 0 y los GOTO y CALL posteriores
;    no se afectan.
;------------------------------------------------------------------------------
LeerTabla:
        MOVLW   HIGH TABLA              ; byte alto de la direccion de TABLA
        MOVWF   PCLATH
        MOVF    PUNTERO,W
        ADDLW   LOW TABLA               ; W = byte bajo de (TABLA + PUNTERO)
        BTFSC   STATUS,C                ; hubo acarreo? entonces corrige PCLATH
        INCF    PCLATH,F
        MOVWF   PCL                     ; salta a TABLA + PUNTERO (un RETLW)

TABLA:                                  ; cada texto termina con un 0
MSG_TITULO      DT      "CONTADOR EVENTOS",0    ; 16 caracteres: llena la linea 1
MSG_PULSOS      DT      "PULSOS: ",0            ; 8 caracteres: columnas 0 a 7

;==============================================================================
;  RETARDOS POR SOFTWARE (calculados para 1 us por ciclo de instruccion)
;  Aqui se pueden usar retardos por software porque el programa no hace
;  nada mas mientras espera. Para medir el tiempo de forma exacta mientras
;  se hacen otras tareas se usa un temporizador con interrupcion.
;==============================================================================

;------------------------------------------------------------------------------
;  Retardo_ms: espera W milisegundos (W de 1 a 255).
;  Conteo de ciclos:
;    lazo interno: 249 vueltas; cada vuelta NOP (1) + DECFSZ (1) + GOTO (2)
;                  = 4 ciclos, salvo la ultima que es NOP (1) + DECFSZ que
;                  salta (2) = 3  ->  248 x 4 + 3 = 995 ciclos
;    cada milisegundo: MOVLW (1) + MOVWF (1) + 995 + DECFSZ (1) + GOTO (2)
;                  = 1000 ciclos = 1000 us = 1 ms
;    total con CALL y RETURN: 1000 x W + 4 us  (por ejemplo, W = 20 -> 20,004 ms)
;------------------------------------------------------------------------------
Retardo_ms:
        MOVWF   CONT_MS                 ; CONT_MS = numero de milisegundos
RMS_UN_MS:
        MOVLW   D'249'
        MOVWF   CONT_US
RMS_INTERNO:
        NOP
        DECFSZ  CONT_US,F               ; CONT_US - 1; si llega a 0 salta el GOTO
        GOTO    RMS_INTERNO
        DECFSZ  CONT_MS,F               ; un milisegundo menos; si llega a 0, termina
        GOTO    RMS_UN_MS
        RETURN

;------------------------------------------------------------------------------
;  Retardo_50us: espera 50 us exactos, contando el CALL y el RETURN.
;    CALL (2) + MOVLW (1) + MOVWF (1) + lazo de 15 vueltas: 14 x 3 + 2 = 44
;    + RETURN (2) = 50 ciclos = 50 us
;------------------------------------------------------------------------------
Retardo_50us:
        MOVLW   D'15'
        MOVWF   CONT_US
R50_LAZO:
        DECFSZ  CONT_US,F
        GOTO    R50_LAZO
        RETURN

        END                             ; fin del programa para el ensamblador
