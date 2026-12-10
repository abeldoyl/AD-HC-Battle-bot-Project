# AD-HC-Battle-bot-Project
# Description
This is the design and build process for a Universal BattleBot receiver PCB. The main goal of this project was to create a compact, durable, universal PCB for both Ant-weight (1lb) and Beetle-weight (3lb) BattleBots divisions, supporting multiple communication methods and allowing adjustable forward and reverse motor control. The PCB also includes safety features to protect the circuit’s electrical components and the driver during combat or other accidents. These features are meant to make the board easily adaptable to different BattleBot chassis designs while maintaining reliable operation in a demanding environment. 
# Table Of Contents
Programming - All coding for the motor controls <br>
Schematics - All Schematics <br>
Build Steps - All of the building steps including Mechanical Drawings, Block Diagrams, and Flowcharts <br>
PCB Designs - All 3D models of PCBs designed for this project <br>
Documents - All documentation including reports, timecards, and powerpoints <br>
# PCB Assembly
This will be where you can find a picture of the 3d PCB design
# Full Schematic
This will be where you can find a picture of the full schematic
# Calibration
This will be where some of the calibration procedures will be
# Troubleshooting
<p>Use these checks to troubleshoot the Universal BattleBot Controller PCB. First inspect for loose connections, damaged or misoriented components, and solder bridges. Disconnect motors during electrical and communication tests to prevent unintended movement. </p>
<p> 1. Barrel Jack — Physical Power Disconnect <br>
Required Equipment: Digital multimeter <br>
1) Disconnect the battery from the PCB. <br>
2) Set the multimeter to continuity mode. <br>
3) Place the probes across the barrel jack's switched contacts. <br>
4) Insert the barrel plug and verify that continuity is broken. <br>
5) Remove the barrel plug and verify that continuity is restored. <br>
Expected Result: The PCB should receive power when the barrel plug is removed and lose power when the plug is inserted. <br>
Potential Issues: Incorrect wiring, damaged switching contacts, or incorrect barrel jack pin assignments. <br> </p>
<p> 2. Voltage Regulation (Buck Converter) <br>
Required Equipment: Digital multimeter <br>
1) Connect an appropriate power supply to the PCB. <br>
2) Set the multimeter to measure DC voltage. <br>
3) Place the black probe on GND and the red probe on the buck converter input. <br>
4) Verify that the input voltage matches the supply voltage. <br>
5) Move the red probe to the buck converter output. <br>
6) Verify that the output remains approximately 3.3 V, including when the communication module is operating. <br>
Expected Result: A stable 3.3 V output. <br>
Potential Issues: Incorrect component values, damaged components, insufficient input voltage, excessive current draw, or incorrect component orientation. <br> </p>
<p> 3. Controller and Bluetooth Communication <br>
Required Equipment: Computer, Arduino Serial Monitor, and Bluetooth controller <br>
1) Connect the ESP32-C3 to the computer using a USB data cable with the PCB supply isolated from the module. <br>
2) Open the Arduino Serial Monitor at 115200 baud. <br>
3) Turn on the Bluetooth controller and place it into pairing mode. <br>
4) Verify that the controller successfully connects and that the reported supervision timeout is acceptable. <br>
5) Center both joysticks and verify that the controller arms. <br>
6) Monitor the outgoing joystick data using UART decoding or temporary serial diagnostic messages. <br>
7) Move each joystick individually and verify that the corresponding values change. <br>
Expected Result: Joystick values should range approximately from 0 to 255, with 128 representing the neutral position. <br>
Potential Issues: Incompatible controller, incorrect Bluetooth configuration, joystick drift, or unacceptable supervision timeout. <br> </p>
<p> 4. UART Communication <br>
Required Equipment: Oscilloscope or logic analyzer <br>
1) Connect the instrument's ground probe to the PCB ground. <br>
2) Connect the first channel to GPIO4 on the ESP32-C3. <br>
3) Connect the second channel to RC7 on the PIC16F1788. <br>
4) Configure UART decoding for 115200 baud, eight data bits, no parity, and one stop bit. <br>
5) Verify that both locations display matching six-byte communication packets. <br>
6) Move the joysticks and verify that the appropriate data bytes change. <br>
Expected Result: Matching UART packets transmitted approximately every 10 ms, with the following structure: 24 80 4A LeftUD LeftLR RightUD <br>
When the controller is idle, the expected packet should roughly be: 24 80 4A 80 80 80 <br>
Potential Issues: Incorrect baud rate, incorrect wiring, missing common ground, damaged connections, or incorrect firmware. <br> </p>
<p> 5. PWM and Directional Outputs <br>
Required Equipment: Oscilloscope <br>
1) Connect the oscilloscope ground probe to the PCB ground. <br>
2) Connect the first channel to RB0 and the second channel to RB3 on the PIC16F1788. <br>
3) Connect and arm the Bluetooth controller. <br>
4) Center both joysticks and verify that both PWM outputs remain LOW. <br>
5) Move each joystick individually and observe the corresponding PWM duty cycle. <br>
6) Verify that the directional output pins change appropriately between forward and reverse commands. <br>
Expected Result: A PWM frequency of approximately 3.9 kHz, with the duty cycle increasing as the joystick moves farther from its neutral position. <br>
Potential Issues: Incorrect microcontroller configuration, invalid UART packets, communication timeout, or incorrect PWM pin assignments. <br> </p>
<p> 6. AND Gate Operation <br>
Required Equipment: Oscilloscope or logic analyzer <br>
1) Verify that each MC74HC1G08 AND gate receives approximately 3.3 V. <br>
2) Connect the instrument to the directional input, PWM input, and output of an AND gate. <br>
3) Command forward and reverse movement using the controller. <br>
4) Verify that the gate output follows the PWM signal when its directional input is HIGH. <br>
5) Verify that the output remains LOW when its directional input is LOW. <br>
6) Repeat the procedure for all four AND gates. <br>
Expected Result: Each AND gate should produce a HIGH output only when both inputs are HIGH. <br>
Potential Issues: Incorrect wiring, missing supply voltage, damaged logic gates, or incorrect directional signals. If all six stages operate correctly but the motors do not respond, inspect the H-bridge motor driver, motor supply voltage, and motor connections before proceeding with further testing. </p>
