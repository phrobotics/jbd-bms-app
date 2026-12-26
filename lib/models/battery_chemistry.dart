enum BatteryChemistry {
  lfp('LFP', 'LiFePO4'),
  nmc('NMC', 'Li-ion / NMC');

  const BatteryChemistry(this.shortLabel, this.label);

  final String shortLabel;
  final String label;

  /// Empty-cell voltage used for the 0% fill on the monitor.
  double get emptyVolts => this == BatteryChemistry.nmc ? 3.00 : 2.50;

  /// Full-cell voltage used for the 100% fill on the monitor.
  double get fullVolts => this == BatteryChemistry.nmc ? 4.20 : 3.65;

  /// Cell fill from 0.0 to 1.0 using this chemistry's voltage window.
  double fillForVolts(double volts) {
    final span = fullVolts - emptyVolts;
    if (span <= 0) return 0;
    return ((volts - emptyVolts) / span).clamp(0.0, 1.0);
  }

  double fillForMillivolts(int millivolts) => fillForVolts(millivolts / 1000.0);
}
