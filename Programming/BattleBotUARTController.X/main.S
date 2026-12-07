
// Hunter Clezie
// RCET3375
// Capstone Project Testing
// https://github.com/abeldoyl/AD-HC-Battle-bot-Project.git

; BattleBot Tank Drive Controller
; PIC16F1788
; UART Receiver with Two Motor PWM Outputs
;
; Based on the 2024 Universal Remote Controller packet:
; 24 ADDRESS 4A JOY1_UD JOY1_LR JOY2_UD
;
; Left motor  = Joystick 1 Up/Down
; Right motor = Joystick 2 Up/Down
;
; Hardware (L293DNE / L298N-style dual H-Bridge):
; Motor-control signals all on one side of 28-pin PIC16F1788
; RB0 (pin 21) = CCP1 PWM, Left Motor Enable (1,2EN)
; RB1 (pin 22) = Left Motor Input 1A
; RB2 (pin 23) = Left Motor Input 2A
; RB3 (pin 24) = CCP2 PWM, Right Motor Enable (3,4EN)
; RB4 (pin 25) = Right Motor Input 3A
; RB5 (pin 26) = Right Motor Input 4A
; RC7 (pin 18) = UART RX
; RC6 (pin 17) = UART TX (optional)
;
; L293DNE uses two direction inputs and one PWM enable per motor.
; Forward: first input LOW, second input HIGH.
; Reverse: first input HIGH, second input LOW.
; PWM enable LOW disables the corresponding motor outputs.

; PIC16F1788 Configuration Bits
    CONFIG FOSC = INTOSC      ; Use internal oscillator
    CONFIG WDTE = OFF         ; Disable Watchdog Timer
    CONFIG PWRTE = ON         ; Enable power-up startup delay
    CONFIG MCLRE = ON         ; Enable external reset pin
    CONFIG CP = OFF           ; Disable program memory protection
    CONFIG CPD = OFF          ; Disable EEPROM data protection
    CONFIG BOREN = ON         ; Reset PIC if supply voltage drops
    CONFIG CLKOUTEN = OFF     ; Disable clock output pin
    CONFIG IESO = OFF         ; Disable oscillator switching at startup
    CONFIG FCMEN = OFF        ; Disable clock failure monitoring
    CONFIG WRT = OFF          ; Disable program memory write protection
    CONFIG PLLEN = OFF        ; Disable PLL clock multiplier
    CONFIG STVREN = ON        ; Reset PIC on stack overflow/underflow
    CONFIG BORV = LO          ; Use lower brown-out reset threshold
    CONFIG LPBOR = OFF        ; Disable low-power brown-out reset
    CONFIG LVP = OFF          ; Disable low-voltage programming

#include <xc.inc>

    ; General Purpose Registers
    ROBOT_ADDR EQU 0x80      ; Address selected on controller
    rx_state EQU 0x20        ; Current receive state
    rx_byte EQU 0x21         ; Most recent UART byte
    rx_address EQU 0x22      ; Robot address from packet
    rx_command EQU 0x23      ; Command byte
    rx_data1 EQU 0x24        ; First joystick data byte
    rx_data2 EQU 0x25        ; Second joystick data byte
    rx_data3 EQU 0x26        ; Third joystick data byte
    left_value EQU 0x27      ; Left joystick position
    right_value EQU 0x28     ; Right joystick position
    left_duty EQU 0x29       ; Left motor PWM value
    right_duty EQU 0x2A      ; Right motor PWM value
    left_dir EQU 0x2B        ; 0 = forward, 1 = reverse
    right_dir EQU 0x2C       ; 0 = forward, 1 = reverse
    armed EQU 0x2D           ; 1 = motor control enabled
    timeout_count EQU 0x2E   ; 0 = no timeout, 1 = timeout

; Reset and Interrupt Vectors
PSECT resetVect,class=CODE,delta=2
ResetVector:
    GOTO Setup

PSECT isrVect,class=CODE,delta=2
InterruptVector:
    GOTO ISRHandler

PSECT code,class=CODE,delta=2

Setup:
; Bank 0 Setup
    ; Clear all program variables
    BANKSEL rx_state
    CLRF rx_state
    CLRF rx_byte
    CLRF rx_address
    CLRF rx_command
    CLRF rx_data1
    CLRF rx_data2
    CLRF rx_data3
    CLRF left_value
    CLRF right_value
    CLRF left_duty
    CLRF right_duty
    CLRF left_dir
    CLRF right_dir
    CLRF armed
    CLRF timeout_count

    ; Start output pins LOW
    BANKSEL LATA
    CLRF LATA
    BANKSEL LATB
    CLRF LATB
    BANKSEL LATC
    CLRF LATC

    ; Clear interrupt flags
    BANKSEL PIR1
    BCF PIR1,0       ; Clear Timer1 flag
    BCF PIR1,1       ; Clear Timer2 flag

    ; Disable interrupts during setup
    BANKSEL INTCON
    BCF INTCON,7     ; Global interrupts OFF
    BCF INTCON,6     ; Peripheral interrupts OFF

; Bank 1 Setup
    ; Set internal oscillator to 16 MHz
    ; PLL disabled
    BANKSEL OSCCON
    MOVLW 0x78
    MOVWF OSCCON

    ; RA0 and RA1 are no longer motor outputs
    BANKSEL TRISA
    BSF TRISA,0
    BSF TRISA,1

    ; Set up all six motor-control pins on PORTB
    ; RB0 and RB3 stay as inputs until PWM is ready
    ; RB1, RB2, RB4, RB5 are direction outputs
    ; RB6 and RB7 stay as inputs for programming
    BANKSEL TRISB
    MOVLW 0xC9       ; 11001001
    MOVWF TRISB

    ; Keep old CCP pins RC1 and RC2 as inputs
    BANKSEL TRISC
    BSF TRISC,1      ; RC1 no longer CCP2 output
    BSF TRISC,2      ; RC2 no longer CCP1 output

    ; UART pin directions
    BCF TRISC,6      ; RC6 / TX
    BSF TRISC,7      ; RC7 / RX

    ; Timer2 period
    ; PWM Frequency = approximately 3906 Hz
    BANKSEL PR2
    MOVLW 0xFF
    MOVWF PR2

    ; Timer1 overflow flag is checked in Main
    BANKSEL PIE1
    BCF PIE1,0       ; TMR1IE = 0

; Digital I/O Setup
    ; Disable analog functions on direction and PWM pins
    BANKSEL ANSELA
    CLRF ANSELA
    BANKSEL ANSELB
    CLRF ANSELB
    BANKSEL ANSELC
    CLRF ANSELC

    ; Move CCP1 and CCP2 to the right side of the PIC
    ; CCP1 = RB0 (APFCON1 bit 6)
    ; CCP2 = RB3 (APFCON1 bit 0)
    ; TX = RC6 and RX = RC7 (unchanged)
    BANKSEL APFCON1
    MOVLW 0x41
    MOVWF APFCON1

; UART Setup
    ; 115200 Baud at 16 MHz
    ; BRGH = 1, BRG16 = 1
    ; Actual baud = approximately 114286
    BANKSEL BAUD1CON
    MOVLW 0x08
    MOVWF BAUD1CON
    BANKSEL SP1BRGH
    CLRF SP1BRGH
    BANKSEL SP1BRGL
    MOVLW 34
    MOVWF SP1BRGL

    ; Asynchronous UART, 8-bit
    ; High-speed transmitter enabled
    BANKSEL TX1STA
    MOVLW 0x24
    MOVWF TX1STA

    ; Enable serial port and receiver
    BANKSEL RC1STA
    MOVLW 0x90
    MOVWF RC1STA

; PWM Setup
    ; Start both motors stopped
    BANKSEL CCPR1L
    CLRF CCPR1L
    BANKSEL CCPR2L
    CLRF CCPR2L

    ; Enable CCP1 PWM mode
    BANKSEL CCP1CON
    MOVLW 0x0C
    MOVWF CCP1CON

    ; Enable CCP2 PWM mode
    BANKSEL CCP2CON
    MOVLW 0x0C
    MOVWF CCP2CON

; Timer1 Setup
    ; Timer1 is used for UART reception timeout
    ; 16 MHz oscillator = 4 MHz instruction clock
    ; Timer1 prescaler = 1:8
    ; Each tick = 2 microseconds
    ; 50 ms = 25000 counts
    ; 65536 - 25000 = 0x9E58
    BANKSEL T1CON
    MOVLW 0x30       ; FOSC/4, 1:8 prescaler, Timer1 OFF
    MOVWF T1CON

    BANKSEL T1GCON
    CLRF T1GCON
    
    BANKSEL TMR1H
    MOVLW 0x9E
    MOVWF TMR1H
    MOVLW 0x58
    MOVWF TMR1L

; Start Timers
    ; Clear old timer interrupt flags
    BANKSEL PIR1
    BCF PIR1,0       ; Clear Timer1 flag
    BCF PIR1,1       ; Clear Timer2 flag

    ; Start Timer2 for PWM
    BANKSEL T2CON
    MOVLW 0x05       ; Prescaler 1:4, Timer2 ON
    MOVWF T2CON

WaitPWM:
    ; Wait for first PWM period to finish
    BANKSEL PIR1
    BTFSS PIR1,1
    GOTO WaitPWM

    ; Enable new PWM output pins on PORTB
    BANKSEL TRISB
    BCF TRISB,0      ; RB0 / CCP1 left motor
    BCF TRISB,3      ; RB3 / CCP2 right motor

    ; Leave interrupts disabled
    ; UART and Timer1 are checked in Main
    ; Timer1 starts after the first valid packet

    GOTO Main

; Main Loop Below Here
Main:
    CALL CheckUARTTimeout
    CALL ServiceUART
    GOTO Main

; UART Receive
ServiceUART:
    BANKSEL RC1STA

    ; Check for overrun error
    BTFSC RC1STA,1
    GOTO UARTOverrun

    ; Check if a byte was received
    BANKSEL PIR1
    BTFSS PIR1,5
    RETURN

    ; Check framing error before reading data
    BANKSEL RC1STA
    BTFSC RC1STA,2
    GOTO UARTFraming

    ; Read received byte
    BANKSEL RC1REG
    MOVF RC1REG,W
    BANKSEL rx_byte
    MOVWF rx_byte
    CALL ParseUART
    RETURN

UARTOverrun:
    ; Restart the UART receiver
    BCF RC1STA,4
    BSF RC1STA,4
    BANKSEL rx_state
    CLRF rx_state
    RETURN

UARTFraming:
    ; Discard damaged byte
    BANKSEL RC1REG
    MOVF RC1REG,W
    BANKSEL rx_state
    CLRF rx_state
    RETURN

; Packet Parser
ParseUART:
    BANKSEL rx_state

    ; State 0: Wait for start byte
    MOVF rx_state,F
    BTFSC STATUS,2
    GOTO WaitStart

    ; State 1: Get robot address
    MOVF rx_state,W
    XORLW 0x01
    BTFSC STATUS,2
    GOTO GetAddress

    ; State 2: Get command
    MOVF rx_state,W
    XORLW 0x02
    BTFSC STATUS,2
    GOTO GetCommand

    ; State 3: Get Data 1
    MOVF rx_state,W
    XORLW 0x03
    BTFSC STATUS,2
    GOTO GetData1

    ; State 4: Get Data 2
    MOVF rx_state,W
    XORLW 0x04
    BTFSC STATUS,2
    GOTO GetData2

    ; State 5: Get Data 3
    MOVF rx_state,W
    XORLW 0x05
    BTFSC STATUS,2
    GOTO GetData3

    CLRF rx_state
    RETURN

WaitStart:
    ; Look for '$' = 0x24
    MOVF rx_byte,W
    XORLW 0x24
    BTFSS STATUS,2
    RETURN

    MOVLW 0x01
    MOVWF rx_state
    RETURN

GetAddress:
    MOVF rx_byte,W
    MOVWF rx_address

    MOVLW 0x02
    MOVWF rx_state
    RETURN

GetCommand:
    MOVF rx_byte,W
    MOVWF rx_command

    MOVLW 0x03
    MOVWF rx_state
    RETURN

GetData1:
    MOVF rx_byte,W
    MOVWF rx_data1

    MOVLW 0x04
    MOVWF rx_state
    RETURN

GetData2:
    MOVF rx_byte,W
    MOVWF rx_data2

    MOVLW 0x05
    MOVWF rx_state
    RETURN

GetData3:
    MOVF rx_byte,W
    MOVWF rx_data3

    ; All six bytes received
    CLRF rx_state
    CALL CheckPacket
    RETURN

; Packet Checking
CheckPacket:
    BANKSEL rx_address

    ; Check robot address
    MOVF rx_address,W
    XORLW ROBOT_ADDR
    BTFSS STATUS,2
    RETURN

    ; Only use the J packet for tank control
    MOVF rx_command,W
    XORLW 0x4A
    BTFSS STATUS,2
    RETURN

    ; Stop Timer1 before checking the reception window
    BANKSEL T1CON
    BCF T1CON,0

    ; Check if the reception window expired
    BANKSEL PIR1
    BTFSC PIR1,0
    GOTO UARTTimeout

    ; Complete valid packet received
    ; Reset the 50 ms reception window
    CALL ResetPacketTimer

    ; Joystick 1 up/down controls left motor
    BANKSEL rx_data1
    MOVF rx_data1,W
    MOVWF left_value

    ; Joystick 2 up/down controls right motor
    MOVF rx_data3,W
    MOVWF right_value

    ; Check whether motors are armed
    MOVF armed,F
    BTFSC STATUS,2
    GOTO CheckArm

    ; Update both motors
    CALL SetLeftMotor
    CALL SetRightMotor
    RETURN

; Startup/Reconnect Safety
CheckArm:
    ; Both joysticks must be near center
    ; before allowing motors to operate

    ; Left joystick >= 120?
    MOVLW 120
    SUBWF left_value,W
    BTFSS STATUS,0
    RETURN

    ; Left joystick <= 136?
    MOVF left_value,W
    SUBLW 136
    BTFSS STATUS,0
    RETURN

    ; Right joystick >= 120?
    MOVLW 120
    SUBWF right_value,W
    BTFSS STATUS,0
    RETURN

    ; Right joystick <= 136?
    MOVF right_value,W
    SUBLW 136
    BTFSS STATUS,0
    RETURN

    ; Both are centered: arm motor control
    MOVLW 0x01
    MOVWF armed
    RETURN

; Left Motor Below Here
SetLeftMotor:
    BANKSEL left_value

    ; Values 137-255 = forward
    MOVLW 137
    SUBWF left_value,W
    BTFSC STATUS,0
    GOTO LeftForward

    ; Values 120-136 = stop
    MOVLW 120
    SUBWF left_value,W
    BTFSC STATUS,0
    GOTO LeftStop

    ; Values 0-119 = reverse
    GOTO LeftReverse

LeftForward:
    ; If direction was reverse, stop first
    BTFSS left_dir,0
    GOTO LeftForwardDuty

    MOVF left_duty,F
    BTFSS STATUS,2
    GOTO LeftStop

    ; Motor stopped: change direction
    BCF left_dir,0

LeftForwardDuty:
    ; Forward: 1A LOW (RB1), 2A HIGH (RB2)
    BANKSEL LATB
    BCF LATB,1
    BSF LATB,2

    BANKSEL left_value

    ; PWM = (Joystick - 128) * 2
    MOVLW 128
    SUBWF left_value,W
    MOVWF left_duty
    LSLF left_duty,F

    MOVF left_duty,W
    BANKSEL CCPR1L
    MOVWF CCPR1L
    RETURN

LeftReverse:
    ; If already in reverse, continue
    BTFSC left_dir,0
    GOTO LeftReverseDuty

    ; Stop before changing direction
    MOVF left_duty,F
    BTFSS STATUS,2
    GOTO LeftStop

    BSF left_dir,0

LeftReverseDuty:
    ; Reverse: 1A HIGH (RB1), 2A LOW (RB2)
    BANKSEL LATB
    BSF LATB,1
    BCF LATB,2

    BANKSEL left_value

    ; Special case: 0 maps to maximum duty
    MOVF left_value,F
    BTFSC STATUS,2
    GOTO LeftReverseFull

    ; PWM = (128 - Joystick) * 2
    MOVF left_value,W
    SUBLW 128
    MOVWF left_duty
    LSLF left_duty,F
    GOTO LeftReverseWrite

LeftReverseFull:
    MOVLW 0xFF
    MOVWF left_duty

LeftReverseWrite:
    MOVF left_duty,W
    BANKSEL CCPR1L
    MOVWF CCPR1L
    RETURN

LeftStop:
    BANKSEL left_duty
    CLRF left_duty

    BANKSEL CCPR1L
    CLRF CCPR1L
    RETURN

; Right Motor Below Here
SetRightMotor:
    BANKSEL right_value

    ; Values 137-255 = forward
    MOVLW 137
    SUBWF right_value,W
    BTFSC STATUS,0
    GOTO RightForward

    ; Values 120-136 = stop
    MOVLW 120
    SUBWF right_value,W
    BTFSC STATUS,0
    GOTO RightStop

    ; Values 0-119 = reverse
    GOTO RightReverse

RightForward:
    ; Stop first if changing from reverse
    BTFSS right_dir,0
    GOTO RightForwardDuty

    MOVF right_duty,F
    BTFSS STATUS,2
    GOTO RightStop

    BCF right_dir,0

RightForwardDuty:
    ; Forward: 3A LOW (RB4), 4A HIGH (RB5)
    BANKSEL LATB
    BCF LATB,4
    BSF LATB,5

    BANKSEL right_value

    ; PWM = (Joystick - 128) * 2
    MOVLW 128
    SUBWF right_value,W
    MOVWF right_duty
    LSLF right_duty,F

    MOVF right_duty,W
    BANKSEL CCPR2L
    MOVWF CCPR2L
    RETURN

RightReverse:
    ; If already in reverse, continue
    BTFSC right_dir,0
    GOTO RightReverseDuty

    ; Stop before reversing
    MOVF right_duty,F
    BTFSS STATUS,2
    GOTO RightStop

    BSF right_dir,0

RightReverseDuty:
    ; Reverse: 3A HIGH (RB4), 4A LOW (RB5)
    BANKSEL LATB
    BSF LATB,4
    BCF LATB,5

    BANKSEL right_value

    ; Special case: 0 maps to maximum duty
    MOVF right_value,F
    BTFSC STATUS,2
    GOTO RightReverseFull

    ; PWM = (128 - Joystick) * 2
    MOVF right_value,W
    SUBLW 128
    MOVWF right_duty
    LSLF right_duty,F
    GOTO RightReverseWrite

RightReverseFull:
    MOVLW 0xFF
    MOVWF right_duty

RightReverseWrite:
    MOVF right_duty,W
    BANKSEL CCPR2L
    MOVWF CCPR2L
    RETURN

RightStop:
    BANKSEL right_duty
    CLRF right_duty

    BANKSEL CCPR2L
    CLRF CCPR2L
    RETURN

; Motor Shutdown Below Here
StopMotors:
    ; Shut off both PWM outputs
    BANKSEL CCPR1L
    CLRF CCPR1L

    BANKSEL CCPR2L
    CLRF CCPR2L

    ; Clear motor speed and direction variables
    BANKSEL left_duty
    CLRF left_duty
    CLRF right_duty
    CLRF left_dir
    CLRF right_dir

    ; Return all H-Bridge direction inputs LOW
    BANKSEL LATB
    BCF LATB,1
    BCF LATB,2
    BCF LATB,4
    BCF LATB,5
    RETURN

; Timer1 UART Watchdog Below Here
ResetPacketTimer:
    ; Timer1 is already stopped by CheckPacket

    ; Reload Timer1 for approximately 50 ms
    BANKSEL TMR1H
    MOVLW 0x9E
    MOVWF TMR1H
    MOVLW 0x58
    MOVWF TMR1L

    ; Clear Timer1 overflow flag
    BANKSEL PIR1
    BCF PIR1,0

    ; Reset timeout count
    BANKSEL timeout_count
    CLRF timeout_count

    ; Restart Timer1
    BANKSEL T1CON
    BSF T1CON,0
    RETURN

; UART Timeout Checking Below Here
CheckUARTTimeout:
    ; Check Timer1 overflow flag
    BANKSEL PIR1
    BTFSS PIR1,0
    RETURN

UARTTimeout:
    ; Stop Timer1 until another valid packet arrives
    BANKSEL T1CON
    BCF T1CON,0

    ; Clear Timer1 overflow flag
    BANKSEL PIR1
    BCF PIR1,0

    ; Increment timeout count
    BANKSEL timeout_count
    INCF timeout_count,F

    ; Reset UART packet parser
    CLRF rx_state

    ; Disable motor control
    CLRF armed

    ; Immediately shut off both motors
    CALL StopMotors
    RETURN

; Interrupt Handler Below Here
ISRHandler:
    ; Interrupts are disabled
    ; Timer1 is checked in Main
    RETFIE

END