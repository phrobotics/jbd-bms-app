class ProtectionStatus {
  const ProtectionStatus(this.bits);

  final int bits;

  bool get cellOverVoltage => _bit(0);
  bool get cellUnderVoltage => _bit(1);
  bool get packOverVoltage => _bit(2);
  bool get packUnderVoltage => _bit(3);
  bool get chargeOverTemp => _bit(4);
  bool get chargeUnderTemp => _bit(5);
  bool get dischargeOverTemp => _bit(6);
  bool get dischargeUnderTemp => _bit(7);
  bool get chargeOverCurrent => _bit(8);
  bool get dischargeOverCurrent => _bit(9);
  bool get shortCircuit => _bit(10);
  bool get frontendIcError => _bit(11);
  bool get softwareLockMos => _bit(12);

  bool get hasFault => bits != 0;

  List<String> get activeLabels {
    final labels = <String>[];
    if (cellOverVoltage) labels.add('Cell over-voltage');
    if (cellUnderVoltage) labels.add('Cell under-voltage');
    if (packOverVoltage) labels.add('Pack over-voltage');
    if (packUnderVoltage) labels.add('Pack under-voltage');
    if (chargeOverTemp) labels.add('Charge over-temperature');
    if (chargeUnderTemp) labels.add('Charge under-temperature');
    if (dischargeOverTemp) labels.add('Discharge over-temperature');
    if (dischargeUnderTemp) labels.add('Discharge under-temperature');
    if (chargeOverCurrent) labels.add('Charge over-current');
    if (dischargeOverCurrent) labels.add('Discharge over-current');
    if (shortCircuit) labels.add('Short circuit');
    if (frontendIcError) labels.add('AFE IC error');
    if (softwareLockMos) labels.add('MOS locked by software');
    return labels;
  }

  bool _bit(int index) => (bits & (1 << index)) != 0;
}
