import { Alert, Button, Loader, Stack, Text } from "@mantine/core";
import { useEffect, useState } from "react";
import { LoadingState } from "../../../models/loadingState";
import { HttpMethod, useAuthApiCall } from "../../../hooks/useAuthApiCall";
import { APIError } from "../../../models/exceptions";
import { ExceptionLayout } from "../ExceptionLayout";

interface SelectTemplateProps {
  templatesPath: string;
  workspaceApplicationIdURI?: string | undefined;
  onSelectTemplate: (templateName: string) => void;
}

export const SelectTemplate: React.FunctionComponent<SelectTemplateProps> = (
  props: SelectTemplateProps,
) => {
  const [templates, setTemplates] = useState<any[] | null>(null);
  const [loading, setLoading] = useState(LoadingState.Loading as LoadingState);
  const apiCall = useAuthApiCall();
  const [apiError, setApiError] = useState({} as APIError);

  useEffect(() => {
    const getTemplates = async () => {
      try {
        const templatesResponse = await apiCall(
          props.templatesPath,
          HttpMethod.Get,
          props.workspaceApplicationIdURI,
        );
        setTemplates(templatesResponse.templates);
        setLoading(LoadingState.Ok);
      } catch (err: any) {
        err.userMessage = "Error retrieving templates";
        setApiError(err);
        setLoading(LoadingState.Error);
      }
    };

    // Fetch resource templates only if not already fetched
    if (!templates) {
      getTemplates();
    }
  }, [
    apiCall,
    props.templatesPath,
    templates,
    props.workspaceApplicationIdURI,
  ]);

  switch (loading) {
    case LoadingState.Ok:
      return templates && templates.length > 0 ? (
        <Stack>
          {templates.map((template: any, i) => {
            return (
              <div key={i}>
                <h2>{template.title}</h2>
                <p>{template.description}</p>
                <Button
                  variant="default"
                  onClick={() => props.onSelectTemplate(template.name)}
                >
                  Create
                </Button>
              </div>
            );
          })}
        </Stack>
      ) : (
        <Alert color="blue">
          <h3>No templates found</h3>
          <p>
            Looks like there aren't any templates registered for this resource
            type.
          </p>
        </Alert>
      );
    case LoadingState.Error:
      return <ExceptionLayout e={apiError} />;
    default:
      return (
        <Stack align="center" mt={20}>
          <Loader size="lg" />
          <Text>Loading templates</Text>
        </Stack>
      );
  }
};
