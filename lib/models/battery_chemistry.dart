enum BatteryChemistry {
  lfp('LFP', 'LiFePO4'),
  nmc('NMC', 'Li-ion / NMC');

  const BatteryChemistry(this.shortLabel, this.label);

  final String shortLabel;
  final String label;
}
