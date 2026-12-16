# AD-HC-Battle-bot-Project
# Description
This is the design and build process for a Universal BattleBot receiver PCB. The main goal of this project was to create a compact, durable, universal PCB for both Ant-weight (1lb) and Beetle-weight (3lb) BattleBots divisions, supporting multiple communication methods and allowing adjustable forward and reverse motor control. The PCB also includes safety features to protect the circuit’s electrical components and the driver during combat or other accidents. These features are meant to make the board easily adaptable to different BattleBot chassis designs while maintaining reliable operation in a demanding environment. 

# Table Of Contents
## Repository Structure

This repository is organized into the following directories
to provide easy access to project resources, designs,
source code, and documentation.

| Directory | Description |
|-----------|-------------|
| [Programming](./Programming) | All source code for motor control and communication. |
| [Schematics](./Schematics) | All electrical and circuit schematics. |
| [Build Steps](./Build%20Steps) | Assembly instructions, mechanical drawings, block diagrams, and flowcharts. |
| [PCB Designs](./PCB%20Designs) | All PCB designs and associated 3D models developed for this project. |
| [Documents](./Documents) | All project documentation, including reports, timecards, and presentations. |
# PCB Assembly
The following 3D renders demonstrate the top and bottom
layouts of the Universal BattleBot Controller PCB.

<table>
  <tr>
    <td align="center">
      <img src="Battle Bot Project Schematics/Full Schematic/Images/BattleBot project PCB Top.png" width="100%">
      <br>
      <b>Figure 1: Top View of PCB</b>
    </td>
    <td align="center">
      <img src="Battle Bot Project Schematics/Full Schematic/Images/BattleBot project PCB Bottom.png" width="100%">
      <br>
      <b>Figure 2: Bottom View of PCB</b>
    </td>
  </tr>
</table>

# Full Schematic
<table>
  <tr>
    <td align="center">
      <img src="Battle Bot Project Schematics/Full Schematic/Images/BattleBot project Full Schematic and pcb.png" width="100%">
      <br>
      <b>Figure 3: Full Schematic</b>
    </td>
  </tr>
</table>

# Troubleshooting Procedures
Use these checks to troubleshoot the Universal BattleBot Controller PCB.
First, inspect for loose connections, damaged or misoriented components,
and solder bridges. Disconnect motors during electrical and communication
tests to prevent unintended movement.

---

## 1. Barrel Jack - Physical Power Disconnect

**Required Equipment:** Digital multimeter

1. Disconnect the battery from the PCB.
2. Set the multimeter to continuity mode and probe the barrel jack's switched contacts.
3. Insert the barrel plug and verify that continuity breaks.
4. Remove the plug and verify that continuity returns.

**Expected Result:** 
- Plug removed: PCB receives power.
- Plug inserted: PCB loses power.

**Possible Issues:**
- Incorrect wiring or pin assignments.
- Damaged switching contacts.

---

## 2. Voltage Regulation (Buck Converter)

**Required Equipment:** Digital multimeter

1. Power the PCB with an appropriate power supply.
2. Measure the DC voltage between GND and the buck converter input.
3. Verify that the input voltage matches the supply voltage.
4. Measure the buck converter output.
5. Verify that the output remains near 3.3 V, including while the communication module operates.

**Expected Result:** Stable 3.3 V output.

**Possible Issues:**
- Incorrect component values or orientation.
- Damaged components.
- Insufficient input voltage.
- Excessive current draw.

---

## 3. Controller and Bluetooth Communication

**Required Equipment:** Computer, Arduino Serial Monitor, and Bluetooth controller

1. Connect the ESP32-C3 to the computer using a USB data cable,
   isolating the PCB supply from the module.
2. Open the Arduino Serial Monitor at 115200 baud.
3. Turn on the controller and enable pairing mode.
4. Confirm that the controller connects and has an acceptable supervision timeout.
5. Center both joysticks and confirm that the controller arms.
6. Monitor outgoing joystick data using UART decoding or temporary serial diagnostics.
7. Move each joystick separately and confirm that its corresponding values change.

**Expected Result:**
- Joystick range: 0-255
- Neutral position: Approximately 128
- Neutral deadband: 120-136
- Accepted Bluetooth supervision timeout: 100-200 ms

**Possible Issues:**
- Incompatible Bluetooth controller.
- Incorrect Bluetooth configuration.
- Joystick drift.
- Unacceptable supervision timeout.

---

## 4. UART Communication

**Required Equipment:** Oscilloscope or logic analyzer

1. Connect the instrument ground to PCB GND.
2. Connect Channel 1 to ESP32-C3 GPIO4 (TX).
3. Connect Channel 2 to PIC16F1788 RC7 (RX).
4. Configure UART decoding using the following settings:
   - Baud Rate: 115200
   - Data Bits: 8
   - Parity: None
   - Stop Bits: 1
5. Confirm that both locations display matching six-byte packets.
6. Move each joystick and verify that the corresponding data bytes change.

**Expected Result:** Matching six-byte packets approximately every 10 ms.

**Packet Structure:**

`24 80 4A LeftUD LeftLR RightUD`

**Idle Packet:**

`24 80 4A 80 80 80`

**Possible Issues:**
- Incorrect baud rate.
- Incorrect UART wiring.
- Missing common ground.
- Damaged connections.
- Incorrect firmware.

---

## 5. PWM and Directional Outputs

**Required Equipment:** Oscilloscope

1. Connect the oscilloscope ground to PCB GND.
2. Connect Channel 1 to PIC16F1788 RB0 (Left PWM).
3. Connect Channel 2 to PIC16F1788 RB3 (Right PWM).
4. Connect and arm the Bluetooth controller.
5. Center both joysticks and verify that both PWM outputs remain LOW.
6. Move each joystick separately and observe the corresponding PWM duty cycle.
7. Verify that the directional output pins switch appropriately between forward and reverse.

**Expected Result:**
- PWM Frequency: Approximately 3.9 kHz
- Neutral Duty Cycle: 0%
- Duty cycle increases as the joystick moves farther from neutral.

**Possible Issues:**
- Incorrect microcontroller configuration.
- Incorrect PWM pin assignments.
- Invalid UART packets.
- Communication timeout.

---

## 6. AND Gate Operation

**Required Equipment:** Oscilloscope or logic analyzer

1. Verify that each MC74HC1G08 AND gate receives approximately 3.3 V.
2. Probe the directional input, PWM input, and output of an AND gate.
3. Command forward and reverse movement.
4. Verify that the output follows PWM when the directional input is HIGH.
5. Verify that the output remains LOW when the directional input is LOW.
6. Repeat this procedure for all four AND gates.

**Expected Result:** The output is HIGH only when both inputs are HIGH.

### AND Gate Truth Table

| Direction Input | PWM Input | Output |
|-----------------|-----------|--------|
| 0               | 0         | 0      |
| 0               | 1         | 0      |
| 1               | 0         | 0      |
| 1               | 1         | 1      |

**Possible Issues:**
- Incorrect wiring.
- Incorrect directional signals.
- Missing supply voltage.
- Damaged AND gates.

---

## Final Troubleshooting

If all six stages operate correctly but the motors do not respond,
inspect the following before further testing:

- H-bridge motor driver.
- Motor supply voltage.
- Motor wiring and connections.
- Damaged or defective motors.

---
