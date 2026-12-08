public with sharing class ModelsApiLlmClient implements LlmClient {

    private final String modelName;

    public ModelsApiLlmClient(String modelName) {
        this.modelName = modelName;
    }

    public String generate(String prompt) {
        aiplatform.ModelsAPI.createGenerations_Request request = new aiplatform.ModelsAPI.createGenerations_Request();
        request.modelName = modelName;
        aiplatform.ModelsAPI_GenerationRequest body = new aiplatform.ModelsAPI_GenerationRequest();
        body.prompt = prompt;
        request.body = body;
        aiplatform.ModelsAPI.createGenerations_Response response = new aiplatform.ModelsAPI().createGenerations(request);
        return response.Code200.generation.generatedText;
    }
}
