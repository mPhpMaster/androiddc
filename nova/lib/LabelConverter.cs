using System;
using System.Collections;
using System.Globalization;
using System.Windows.Data;

public sealed class NovaLabelConverter : IValueConverter {
    public IDictionary Labels { get; set; }
    public object Convert(object value, Type targetType, object parameter, CultureInfo culture) {
        string key = value as string;
        return key != null && Labels.Contains(key) ? Labels[key] : value;
    }
    public object ConvertBack(object value, Type targetType, object parameter, CultureInfo culture) {
        return Binding.DoNothing;
    }
}
