using Xunit;

namespace CorrectEqn.Core.Tests.Editor;

// LatexVocabulary.Build caches one entry per process. Tests that assert which instance it returns
// belong in this collection, which xUnit runs alone after all parallel collections finish.
[CollectionDefinition(Name, DisableParallelization = true)]
public sealed class VocabularyCacheCollection
{
    public const string Name = "LatexVocabulary cache";
}
