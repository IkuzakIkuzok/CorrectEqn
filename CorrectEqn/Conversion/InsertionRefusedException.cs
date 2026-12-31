#nullable enable
using System;

namespace CorrectEqn.Conversion;

// Word refuses the insertion at this place. Message is the text shown to the user.
internal sealed class InsertionRefusedException(string message, Exception? inner = null) : Exception(message, inner);
